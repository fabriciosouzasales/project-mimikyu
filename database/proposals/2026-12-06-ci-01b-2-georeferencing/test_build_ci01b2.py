"""CI-01B-2 — testes da reconciliação da coleta do IBGE e da geração da 5411 (sem banco, sem rede).
Executar nesta pasta: python -m unittest test_build_ci01b2 -v
"""
import json
import os
import tempfile
import unittest

import build_ci01b2 as b

REF_HEADER = "municipio_id,municipio_nome,uf_id,uf_sigla,uf_nome,regiao_imediata_id,regiao_imediata_nome_original\n"
PT_HEADER = ",".join(b.POINT_COLUMNS) + "\n"
EXC_HEADER = "code,name,uf,reason,added_on\n"

# Pontos reais de AL (IBGE, malhas v3) e um fictício de MT para a exceção.
MACEIO = "2704302,-9.5224,-35.7114,509.32,-9.7131,-9.371,-35.8144,-35.5585,2026-12-06"
ARAPIRACA = "2700300,-9.7493,-36.641,345.655,-9.8818,-9.6354,-36.7545,-36.5414,2026-12-06"
SORRISO = "5107925,-12.7373,-55.6814,9293.629,-13.6662,-11.7216,-56.1167,-55.0851,2026-12-06"
BOA_ESPERANCA_FICTICIO = "5101837,-12.9,-55.4,1000,-13.0,-12.8,-55.5,-55.3,2026-12-06"


class Base(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp()
        self.ref_path = self.file("ref.csv", REF_HEADER + "\n".join([
            "2700300,Arapiraca,27,AL,Alagoas,270002,Arapiraca",
            "2704302,Maceió,27,AL,Alagoas,270001,Maceió",
            "5101837,Boa Esperança do Norte,51,MT,Mato Grosso,510008,Sorriso",
            "5107925,Sorriso,51,MT,Mato Grosso,510008,Sorriso",
        ]) + "\n")
        self.reference = b.load_reference(self.ref_path)

    def file(self, name, text):
        p = os.path.join(self.dir, name)
        with open(p, "w", encoding="utf-8", newline="") as f:
            f.write(text)
        return p

    def exceptions(self, codes):
        rows = "".join(f'{c},Nome,MT,"motivo, com vírgula",2026-12-06\n' for c in codes)
        return b.load_exceptions(self.reference, self.file("exc.csv", EXC_HEADER + rows))

    def points(self, *lines):
        return self.file("pts.csv", PT_HEADER + "".join(line + "\n" for line in lines))

    def assertRefused(self, path, exceptions, fragment):
        with self.assertRaises(b.CoverageError) as ctx:
            b.reconcile(path, self.reference, exceptions)
        self.assertIn(fragment, str(ctx.exception))


class Reconcile(Base):
    def test_cobertura_completa_sem_excecoes(self):
        rows = b.reconcile(self.points(MACEIO, ARAPIRACA, SORRISO, BOA_ESPERANCA_FICTICIO), self.reference, self.exceptions([]))
        self.assertEqual([r[0] for r in rows], [2700300, 2704302, 5101837, 5107925])

    def test_ausencia_autorizada(self):
        rows = b.reconcile(self.points(MACEIO, ARAPIRACA, SORRISO), self.reference, self.exceptions([5101837]))
        self.assertEqual(len(rows), 3)
        self.assertNotIn(5101837, [r[0] for r in rows])

    def test_ausencia_nao_autorizada(self):
        self.assertRefused(self.points(MACEIO, SORRISO), self.exceptions([5101837]), "ausências não autorizadas")

    def test_codigo_excedente(self):
        self.assertRefused(self.points(MACEIO, ARAPIRACA, SORRISO, "2799999,-9.5,-36,10,-9.6,-9.4,-36.1,-35.9,2026-12-06"),
                           self.exceptions([5101837]), "excedente")

    def test_codigo_duplicado(self):
        self.assertRefused(self.points(MACEIO, MACEIO, ARAPIRACA, SORRISO), self.exceptions([5101837]), "repetido")

    def test_coordenada_invalida(self):
        self.assertRefused(self.points(MACEIO.replace("-9.5224", "abc"), ARAPIRACA, SORRISO), self.exceptions([5101837]), "não numérico")
        self.assertRefused(self.points(MACEIO.replace("-9.5224", "nan"), ARAPIRACA, SORRISO), self.exceptions([5101837]), "não finito")

    def test_centroide_fora_do_retangulo(self):
        self.assertRefused(self.points(MACEIO.replace("-9.5224", "-9.9"), ARAPIRACA, SORRISO), self.exceptions([5101837]), "fora do retângulo")

    def test_centroide_fora_do_brasil(self):
        fora = "2704302,10.5,-35.7,509.32,10.0,11.0,-36.0,-35.0,2026-12-06"
        self.assertRefused(self.points(fora, ARAPIRACA, SORRISO), self.exceptions([5101837]), "fora do Brasil")

    def test_uf_divergente(self):
        self.ref_path = self.file("ref.csv", open(self.ref_path, encoding="utf-8").read().replace("2704302,Maceió,27", "2704302,Maceió,26"))
        self.reference = b.load_reference(self.ref_path)
        self.assertRefused(self.points(MACEIO, ARAPIRACA, SORRISO), self.exceptions([5101837]), "UF divergente")

    def test_coleta_parcial(self):
        self.assertRefused(self.points(MACEIO), self.exceptions([5101837]), "ausências não autorizadas")

    def test_excecao_removida_apos_atualizacao_da_fonte(self):
        pts = self.points(MACEIO, ARAPIRACA, SORRISO, BOA_ESPERANCA_FICTICIO)
        self.assertRefused(pts, self.exceptions([5101837]), "exceção presente na coleta")
        self.assertEqual(len(b.reconcile(pts, self.reference, self.exceptions([]))), 4)

    def test_lista_de_excecoes_invalida(self):
        with self.assertRaises(b.CoverageError):
            self.exceptions([9999999])
        with self.assertRaises(b.CoverageError):
            self.exceptions([5101837, 5101837])

    def test_colunas_inesperadas(self):
        p = self.file("pts.csv", "code,lat\n2704302,-9.5\n")
        self.assertRefused(p, self.exceptions([5101837]), "colunas inesperadas")


class Report(Base):
    def setUp(self):
        super().setUp()
        self.pts = self.points(MACEIO, ARAPIRACA, SORRISO)
        self.exc = self.exceptions([5101837])
        self.rows = b.reconcile(self.pts, self.reference, self.exc)

    def report(self, **over):
        rep = {"csv_sha256": b.sha(self.pts), "total": 3, "missing": [{"code": 5101837}], "excess": [],
               "queried_at_utc": "2026-12-06T12:00:00Z"}
        rep.update(over)
        return self.file("rep.json", json.dumps(rep))

    def test_relatorio_confere(self):
        rep = b.verify_report(self.pts, self.rows, self.exc, self.report())
        self.assertEqual(rep["total"], 3)

    def test_relatorio_divergente(self):
        for over, msg in [({"csv_sha256": "0" * 64}, "hash"), ({"total": 4}, "total"),
                          ({"missing": []}, "ausências"), ({"excess": [{"code": 1}]}, "excedentes")]:
            with self.assertRaises(b.CoverageError) as ctx:
                b.verify_report(self.pts, self.rows, self.exc, self.report(**over))
            self.assertIn(msg, str(ctx.exception))
        with self.assertRaises(b.CoverageError):
            b.verify_report(self.pts, self.rows, self.exc, os.path.join(self.dir, "nao-existe.json"))

    def test_5411_sem_linha_para_a_excecao(self):
        rep = b.verify_report(self.pts, self.rows, self.exc, self.report())
        sql = b.build_5411(self.rows, self.exc, rep)
        self.assertNotIn("(5101837,", sql)
        self.assertIn("municipality_code in (5101837)", sql)
        self.assertIn(f"<> {len(self.rows)} then", sql)
        # soma exata: (-9.7493 - 36.641) + (-9.5224 - 35.7114) + (-12.7373 - 55.6814)
        self.assertEqual(str(b.coordinate_checksum(self.rows)), "-160.0428")
        post = b.build_points_post(self.rows, self.exc)
        self.assertIn("= -160.0428", post)


class PointsPost(Base):
    def setUp(self):
        super().setUp()
        self.rows = b.reconcile(self.points(MACEIO, ARAPIRACA, SORRISO), self.reference, self.exceptions([5101837]))

    def test_somas_de_area_e_retangulo(self):
        area, bbox = b.shape_checksums(self.rows)
        self.assertEqual(str(area), str(b.Decimal("345.655") + b.Decimal("509.32") + b.Decimal("9293.629")))
        self.assertEqual(str(bbox), str(sum(b.Decimal(x) for x in (
            "-9.8818", "-9.6354", "-36.7545", "-36.5414", "-9.7131", "-9.371", "-35.8144", "-35.5585",
            "-13.6662", "-11.7216", "-56.1167", "-55.0851"))))

    def test_caso_de_referencia_e_excecao(self):
        d, u = b.reference_expectation(self.rows)
        self.assertEqual((str(d), str(u)), ("104.985", "23.222"))
        post = b.build_points_post(self.rows, self.exceptions([5101837]))
        self.assertIn("'distancia_referencia'", post)
        self.assertIn("- 104.985) <= 0.5", post)
        self.assertIn("where m.code = 5101837) is not distinct from 'REFERENCE_MISSING'", post)
        self.assertIn("'soma_area'", post)
        self.assertIn("'soma_retangulo'", post)
        self.assertIn("'codigos_integros'", post)

    def test_caso_de_referencia_ausente_para(self):
        rows = [r for r in self.rows if r[0] != 2700300]
        with self.assertRaises(b.CoverageError):
            b.reference_expectation(rows)


if __name__ == "__main__":
    unittest.main()
