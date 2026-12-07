"""Cadastro geral / 5414 — gera a aplicação das restrições etárias no servidor a partir dos textos canônicos.
Cada função existente é recriada com o MESMO corpo do arquivo canônico, mais uma única linha (ou bloco)
de guarda. Gera também o ROLLBACK B correspondente (corpos originais) e as impressões md5 para PRE/POST.
"""
import hashlib
import os

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
SCHEMA = os.path.join(REPO, "database", "schema")

NOT_AUTH = "    raise exception 'NOT_AUTHENTICATED' using errcode = '28000';\n  end if;\n"
GUARDS = [
    # (arquivo canônico, início do bloco, delimitador, âncora, linhas inseridas depois da âncora, assinatura)
    ("5408_create_collector_location.sql", "create function public.set_my_collector_location(", "$fn$",
     NOT_AUTH, "  perform public.platform_require_adult(v_uid);\n", "public.set_my_collector_location(integer, integer, text, text)"),
    ("5307_create_set_collection_visibility_function.sql", "CREATE OR REPLACE FUNCTION public.set_collection_visibility(", "$$",
     "        RAISE EXCEPTION 'INVALID_VISIBILITY' USING ERRCODE = '22023';\n    END IF;\n",
     "    IF v_target = 'PUBLIC' THEN\n        PERFORM public.platform_require_adult(v_user);\n    END IF;\n", "public.set_collection_visibility(uuid, text)"),
    ("5412_add_country_network_reach.sql", "create or replace function public.save_my_network_profile(", "$fn$",
     NOT_AUTH, "  perform public.platform_require_adult(v_uid);\n", "public.save_my_network_profile(text, text)"),
    ("5409_create_network_participation_foundation.sql", "create function public.grant_my_network_consent(", "$fn$",
     NOT_AUTH, "  perform public.platform_require_adult(v_uid);\n", "public.grant_my_network_consent(text, text)"),
    ("5409_create_network_participation_foundation.sql", "create function public.network_apply(", "$fn$",
     "  if v_next = 'ACTIVE' then\n", "    perform public.platform_require_adult(p_uid);\n", "public.network_apply(uuid, text)"),
]


def read(name):
    with open(os.path.join(SCHEMA, name), encoding="utf-8") as f:
        return f.read()


def block(name, start, delim):
    s = read(name)
    i = s.index(start)
    opener = ("as " if delim == "$fn$" else "AS ") + delim
    j = s.index(opener, i) + len(opener)
    k = s.index(delim + ";", j)
    head = s[i:j]
    body = s[j:k]
    if not head.lower().startswith("create or replace"):
        head = "create or replace" + head[len("create"):]
    return head, body, delim


def md5(t):
    return hashlib.md5(t.encode("utf-8")).hexdigest()


def functions():
    out = []
    for name, start, delim, anchor, guard, sig in GUARDS:
        head, body, d = block(name, start, delim)
        assert body.count(anchor) >= 1, (name, anchor)
        new_body = body.replace(anchor, anchor + guard, 1)
        out.append({"sig": sig, "source": name, "head": head, "old": body, "new": new_body, "delim": d,
                    "old_md5": md5(body), "new_md5": md5(new_body), "guard": guard})
    return out


HELPERS = """-- Recusa recursos restritos a adultos (localização com CEP, coleção pública, Rede). Faixa desconhecida também
-- recusa: a conta declara mês e ano antes (tela "Antes de continuar"). Interna, sem EXECUTE para a API.
create function public.platform_require_adult(p_uid uuid)
returns void
language plpgsql
stable
set search_path = ''
as $fn$
declare
  v_band text;
begin
  select public.platform_age_band(public.platform_age_years(p.birth_year, p.birth_month, current_date)) into v_band
    from public.user_age_profile p where p.user_id = p_uid;
  if v_band is distinct from 'ADULT' then
    raise exception 'AGE_RESTRICTED' using errcode = '42501';
  end if;
end
$fn$;

"""


def migration():
    parts = ["""/*
================================================================
Projeto.....: Project Mimikyu — MMKYU Collector
Query.......: 5414 - Restrições etárias aplicadas no servidor (depende da 5413, mesmo manifesto)
Versão......: 1.1 (2026-12-07, rodada A — PROPOSTA, NÃO EXECUTADA; 1.1: sem bloqueio global da API).
              Gerada por build_5414.py (não editar).
Contrato....: CI-01 §18 (política etária: proteções pontuais por exposição — menores sem localização com
              CEP, coleção pública e Rede; colecionismo privado preservado para todas as faixas).
Escopo......: (1) platform_require_adult(uid): recusa AGE_RESTRICTED (42501) se a faixa não for ADULT.
              Chamada em set_my_collector_location, set_collection_visibility (só ao tornar PUBLIC),
              save_my_network_profile, grant_my_network_consent e network_apply (só na transição para
              ACTIVE: ativar/retomar). Cada função é recriada com o MESMO corpo canônico + a guarda.
              Remover localização, tornar PRIVATE, pausar e sair continuam livres. Nenhuma outra função,
              tabela ou configuração muda; não há bloqueio global da API.
================================================================
*/
begin;

set local lock_timeout = '5s';

""", HELPERS]
    for f in functions():
        parts.append(f"\n-- {f['sig']}: corpo canônico de {f['source']} + guarda etária.\n")
        parts.append(f"{f['head']}{f['new']}{f['delim']};\n")
    parts.append("""
revoke all on function public.platform_require_adult(uuid) from public;
revoke all on function public.platform_require_adult(uuid) from anon;
revoke all on function public.platform_require_adult(uuid) from authenticated;

notify pgrst, 'reload schema';

commit;
""")
    return "".join(parts)


def rollback_b_functions():
    out = ["\n-- Corpos canônicos anteriores à 5414 (restaurados antes de remover a guarda).\n"]
    for f in functions():
        out.append(f"{f['head']}{f['old']}{f['delim']};\n\n")
    return "".join(out)


if __name__ == "__main__":
    for f in functions():
        print(f["sig"], f["old_md5"], "->", f["new_md5"])
