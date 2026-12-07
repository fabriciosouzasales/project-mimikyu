"""CI-01B-2 / Gate 5B-C — testes do gerador do encerramento (modo bind), sem banco.
Executar nesta pasta: python -B -m unittest test_build_closeout -v
Usa UUIDs aleatórios gerados no próprio teste (nenhuma conta real) e saídas IDENT sintéticas.
"""
import hashlib
import json
import os
import re
import shutil
import tempfile
import unittest
import uuid
from datetime import datetime, timezone

import build_closeout as bc

INI, FIM, SAIDA = "2026-12-07T19:00Z", "2026-12-08T19:00Z", "2026-12-08T12:00Z"
CRIADA = int(datetime(2026, 12, 7, 20, 0, tzinfo=timezone.utc).timestamp())
LOGIN = int(datetime(2026, 12, 8, 11, 0, tzinfo=timezone.utc).timestamp())


def sha(u):
    return hashlib.sha256(u.encode("utf-8")).hexdigest()


def fecho_real():
    return sorted(bc.MINIMO + ["auth.identities(user_id)>auth.users:c", "auth.sessions(user_id)>auth.users:c",
                               "public.collection(owner_user_id)>auth.users:r",
                               "T:public.collector_location:trg_collector_location_forget_postal_check:25:public.collector_postal_check_forget"])


class Bind(unittest.TestCase):
    def setUp(self):
        self.src = tempfile.mkdtemp()
        bc.build_templates(self.src)
        self.out = os.path.join(self.src, "bound")
        self.u = str(uuid.uuid4())
        self.ident = self.write_ident()

    def tearDown(self):
        shutil.rmtree(self.src, ignore_errors=True)

    def write_ident(self, **over):
        fecho = over.pop("fecho", fecho_real())
        obj = {"executor": "postgres", "barreira_5389_modo": "OPEN", "identidades_5389": 0, "descoberta_fechada": True,
               "visibilidade_total": True, "candidato_unico": True, "titular_sha256": sha(self.u),
               "criada_em_epoch": CRIADA, "ultimo_login_epoch": LOGIN, "fecho": fecho, "fecho_md5": bc.fecho_md5_py(fecho),
               "sem_cep_orfao": True}
        obj.update(over)
        p = os.path.join(self.src, "passo01.stdout.json")
        with open(p, "w", encoding="utf-8") as f:
            json.dump([{"ci01b2_closeout_ident": obj}], f)
        return p

    def run_bind(self, **kw):
        a = dict(ident_path=self.ident, ini=INI, fim=FIM, saida=SAIDA, uuid_text=self.u, jwt_min=60, out_dir=self.out, src=self.src)
        a.update(kw)
        return bc.bind(**a)

    def bound(self):
        if not os.path.isdir(self.out):
            return {}
        res = {}
        for n in os.listdir(self.out):
            with open(os.path.join(self.out, n), encoding="utf-8") as f:
                res[n] = f.read()
        return res

    def test_ok_sem_marcadores_e_sem_uuid(self):
        self.run_bind()
        files = self.bound()
        self.assertEqual(sorted(files), ["BIND_RECORD.json", "CLOSEOUT_CLOSE_MANIFEST.txt", "CLOSEOUT_POST_readonly.sql",
                                         "CLOSEOUT_PRE_readonly.sql", "CLOSEOUT_VERIFY_1_MANIFEST.txt", "CLOSEOUT_VERIFY_2_MANIFEST.txt",
                                         "CLOSEOUT_WRITE.sql"])
        for n, t in files.items():
            self.assertNotIn("<<", t, n)
            self.assertNotIn(self.u, t, n)
            self.assertNotIn(self.u.replace("-", ""), t, n)
        self.assertIn("timestamptz '2026-12-08 13:05:00+00'", files["CLOSEOUT_WRITE.sql"])  # saída + 60 + 5 min

    def test_manifestos_e_registro(self):
        _, rec = self.run_bind()
        with open(os.path.join(self.out, "CLOSEOUT_CLOSE_MANIFEST.txt"), encoding="utf-8") as f:
            m = f.read().splitlines()[1:]
        self.assertEqual([l.split("|")[3] for l in m], ["gate", "write", "gate"])
        for l in m:
            n, h = l.split("|")[1].split("\\")[-1], l.split("|")[2]
            with open(os.path.join(self.out, n), "rb") as f:
                self.assertEqual(h, hashlib.sha256(f.read()).hexdigest())
        self.assertEqual(rec["close_nao_antes_utc"], "2026-12-08 13:05:00+00")
        self.assertIn("CLOSEOUT_WRITE.sql", rec["arquivos"])
        with open(self.ident, "rb") as f:
            self.assertEqual(rec["ident_stdout_sha256"], hashlib.sha256(f.read()).hexdigest())

    def test_mesma_impressao_dos_outros_em_pre_post_write(self):
        self.run_bind()
        f = self.bound()
        exp = bc.outros(f"'{sha(self.u)}'")
        self.assertIn(exp, f["CLOSEOUT_PRE_readonly.sql"])
        self.assertIn(exp, f["CLOSEOUT_POST_readonly.sql"])
        self.assertEqual(f["CLOSEOUT_WRITE.sql"].count(bc.outros("v_sha")), 2)

    def test_uuid_de_outra_conta_bloqueado_sem_gravar(self):
        with self.assertRaisesRegex(ValueError, "não corresponde"):
            self.run_bind(uuid_text=str(uuid.uuid4()))
        self.assertEqual(self.bound(), {})

    def test_fecho_com_aresta_desconhecida_bloqueado(self):
        self.ident = self.write_ident(fecho=fecho_real() + ["public.nova_tabela(user_id)>public.user_profile:c"])
        with self.assertRaisesRegex(ValueError, "fora da lista autorizada"):
            self.run_bind()
        self.ident = self.write_ident(fecho=fecho_real() + ["auth.nova(user_id)>auth.users:c"])
        with self.assertRaisesRegex(ValueError, "fora da lista autorizada"):
            self.run_bind()
        self.ident = self.write_ident(fecho=fecho_real() + ["T:public.user_profile:novo_gatilho:9:public.f"])
        with self.assertRaisesRegex(ValueError, "fora da lista autorizada"):
            self.run_bind()
        # mesmo gatilho recriado em nível de instrução (tgtype 24) ou com outra função → fora da lista
        base = [k for k in fecho_real() if not k.startswith("T:")]
        self.ident = self.write_ident(fecho=base + ["T:public.collector_location:trg_collector_location_forget_postal_check:24:public.collector_postal_check_forget"])
        with self.assertRaisesRegex(ValueError, "fora da lista autorizada"):
            self.run_bind()
        self.ident = self.write_ident(fecho=base + ["T:public.collector_location:trg_collector_location_forget_postal_check:25:public.outra_funcao"])
        with self.assertRaisesRegex(ValueError, "fora da lista autorizada"):
            self.run_bind()
        self.assertEqual(self.bound(), {})

    def test_fecho_inconsistente_ou_incompleto_bloqueado(self):
        self.ident = self.write_ident(fecho_md5="0" * 32)
        with self.assertRaisesRegex(ValueError, "não confere"):
            self.run_bind()
        self.ident = self.write_ident(fecho=["auth.identities(user_id)>auth.users:c"])
        with self.assertRaisesRegex(ValueError, "mínimas"):
            self.run_bind()

    def test_ident_reprovado_bloqueado(self):
        for over, msg in [({"sem_cep_orfao": False}, "reprovado"), ({"visibilidade_total": False}, "reprovado"),
                          ({"descoberta_fechada": False}, "reprovado"), ({"barreira": "OPEN"}, "barreira 5389"),
                          ({"identidades_teste": 0}, "barreira 5389"), ({"barreira_5389_modo": None}, "barreira 5389"),
                          ({"titular_sha256": None}, "impressão")]:
            self.ident = self.write_ident(**over)
            with self.assertRaisesRegex(ValueError, msg):
                self.run_bind()
        self.assertEqual(self.bound(), {})

    def test_janela_e_saida(self):
        for kw, msg in [({"ini": FIM, "fim": INI}, "vazia"), ({"fim": "2026-12-20T19:00Z"}, "7 dias"),
                        ({"ini": "2026-12-07 19:00"}, "data"), ({"ini": "2026-12-07T21:00Z"}, "fora da janela"),
                        ({"saida": "2026-12-08T10:00Z"}, "último login"), ({"jwt_min": 2}, "JWT"),
                        ({"uuid_text": "nao-e-uuid"}, "formato")]:
            with self.assertRaisesRegex(ValueError, msg):
                self.run_bind(**kw)
            self.assertEqual(self.bound(), {}, kw)

    def test_barreira_5389_open_aceita(self):
        for modo in ("OPEN", "CLOSED", "TEST"):
            self.ident = self.write_ident(barreira_5389_modo=modo, identidades_5389=2)
            shutil.rmtree(self.out, ignore_errors=True)
            self.run_bind()
            self.assertTrue(self.bound())

    def test_uuid_maiusculo_normalizado(self):
        self.run_bind(uuid_text="  " + self.u.upper() + " ")
        self.assertTrue(self.bound())

    def test_modelos_versionados_sem_identificador(self):
        for n in os.listdir(self.src):
            if n.endswith(".sql") or n.endswith(".txt"):
                with open(os.path.join(self.src, n), encoding="utf-8") as f:
                    t = f.read()
                self.assertIsNone(re.search(r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}", t), n)
                if n.endswith(".sql"):
                    self.assertIsNone(re.search(r"[0-9a-f]{64}", t), n)

    def test_lista_autorizada_coerente(self):
        for k in bc.MINIMO:
            self.assertEqual(bc.ALLOWLIST[k][0], "PROPRIOS")
        self.assertEqual(bc.fecho_md5_py(["b", "a"]), hashlib.md5(b"a,b").hexdigest())


if __name__ == "__main__":
    unittest.main()
