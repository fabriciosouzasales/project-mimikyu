import Link from "next/link";
import { Alert } from "@/components/ui/alert";
import type { NetworkRestriction } from "@/lib/network/network-core";
import { formatDayLabel } from "@/lib/conexao/requests-core";
import { restrictionBanner } from "@/lib/conexao/sanctions-core";

/**
 * CI-03c-2b — faixa de restrição individual (suspensão, cautelar ou encerramento) nas telas da Rede. Dados só do
 * próprio titular (get_my_network_status). Sem restrição, nada aparece. O detalhe e o pedido de revisão ficam em
 * Configurações → Decisões da moderação.
 */
export function RestrictionBanner({ restriction }: { restriction: NetworkRestriction | null | undefined }) {
  const text = restrictionBanner(restriction ?? null, formatDayLabel);
  if (!text) return null;
  return (
    <Alert variant="warning" className="mb-4">
      {text}{" "}
      <Link href="/configuracoes#decisoes-da-moderacao" className="font-medium underline underline-offset-2">
        Ver decisão
      </Link>
    </Alert>
  );
}
