// DASH-V1-04B — cores dos gráficos no formato que o zrender interpreta (causa do erro
// "reading 'length'" em interpolate1DArray). Executar: node --experimental-strip-types --test lib/charts/hsl-token.test.ts

import assert from "node:assert/strict";
import { test } from "node:test";
import { parse } from "zrender/lib/tool/color.js";
import { withAlpha, zrenderHsl } from "./hsl-token.ts";

test("o formato de espaços do CSS não é interpretado pelo zrender (a causa)", () => {
  assert.equal(parse("hsl(37 68% 58%)"), undefined);
  assert.equal(parse("hsl(37 68% 58% / 0.3)"), undefined);
});

test("tokens convertidos são interpretados, com e sem transparência", () => {
  assert.equal(zrenderHsl("37 68% 58%"), "hsl(37, 68%, 58%)");
  assert.deepEqual(parse(zrenderHsl(" 37 68% 58% ")), [221, 165, 75, 1]);
  assert.equal(withAlpha(zrenderHsl("37 68% 58%"), 0.3), "hsla(37, 68%, 58%, 0.3)");
  assert.deepEqual(parse(withAlpha(zrenderHsl("37 68% 58%"), 0.3)), [221, 165, 75, 0.3]);
  assert.equal(withAlpha("#dca54b", 0.5), "#dca54b80");
  assert.equal(zrenderHsl("37 68% 58% / 0.5"), "hsl(37 68% 58% / 0.5)"); // fora do padrão: repassado
});
