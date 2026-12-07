/**
 * Traduz mensagens de erro do Supabase Auth para uma linguagem útil ao usuário final.
 * Mensagens não mapeadas caem num fallback genérico — nunca expomos detalhes técnicos crus.
 */
export function traduzirErroAuth(message: string): string {
  const mapa: Record<string, string> = {
    "Invalid login credentials": "E-mail ou senha incorretos.",
    "Email not confirmed": "Confirme seu e-mail antes de entrar — verifique sua caixa de entrada.",
    "User already registered": "Já existe uma conta com este e-mail.",
    "Password should be at least 6 characters": "A senha precisa ter pelo menos 6 caracteres.",
  };

  if (mapa[message]) {
    return mapa[message];
  }

  // Mensagens originadas do trigger handle_new_user() (ver
  // database/schema/1020_create_handle_new_user_function.sql). O GoTrue
  // (Supabase Auth) costuma envolver a exceção do Postgres numa mensagem
  // genérica ("Database error saving new user") em vez de repassar o texto
  // exato do RAISE EXCEPTION — por isso o match é por substring nos dois
  // lados. IMPORTANTE: o formato exato ainda não foi confirmado contra um
  // cadastro real com username inválido/indisponível; validar em produção e
  // ajustar este mapeamento se o texto observado divergir.
  const contains = (needle: string) => message.toLowerCase().includes(needle.toLowerCase());

  if (contains("username indisponível") || contains("já está em uso") || contains("user_profile_username_unique")) {
    return "Este nome de usuário já está em uso. Escolha outro.";
  }
  if (contains("username inválido") || contains("username é obrigatório")) {
    return "Nome de usuário inválido: use de 3 a 20 caracteres (letras minúsculas, números e _).";
  }
  if (contains("nome de exibição é obrigatório")) {
    return "Informe um nome de exibição.";
  }
  // Recusas do gatilho platform_record_signup() (5413) — o formulário valida antes; isto cobre divergências.
  if (contains("minor_signup_closed")) {
    return "O cadastro de 12 a 16 anos estará disponível em breve, com a participação de um responsável.";
  }
  if (contains("under_minimum_age")) {
    return "O MMKYU Collector está disponível a partir de 12 anos.";
  }
  if (contains("birth_month_required") || contains("invalid_birth_month")) {
    return "Confira o mês e o ano de nascimento.";
  }
  if (contains("legal_acceptance_required")) {
    return "Para criar a conta, aceite os Termos Gerais de Uso e confirme que leu a Política de privacidade.";
  }
  if (contains("database error saving new user")) {
    return "Não foi possível concluir o cadastro. Verifique se o nome de usuário escolhido é válido e ainda não está em uso.";
  }

  return "Não foi possível concluir a operação. Tente novamente em instantes.";
}
