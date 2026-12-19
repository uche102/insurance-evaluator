import { keccak256, toHex } from "viem";

export type CanonicalObservation = { source: string; latitudeE6: bigint; longitudeE6: bigint; observedAt: bigint; rainfallMm: bigint; unit: string; freshness: string };
const u = (n: bigint, bytes: number) => { if (n < 0n || n >= (1n << BigInt(bytes * 8))) throw new Error(`unsigned ${bytes}-byte overflow`); return n.toString(16).padStart(bytes * 2, "0"); };
const i = (n: bigint, bytes: number) => { const min = -(1n << BigInt(bytes * 8 - 1)); const max = (1n << BigInt(bytes * 8 - 1)) - 1n; if (n < min || n > max) throw new Error(`signed ${bytes}-byte overflow`); return u(n < 0n ? (1n << BigInt(bytes * 8)) + n : n, bytes); };
const field = (s: string) => { const bytes = new TextEncoder().encode(s); return u(BigInt(bytes.length), 4) + Array.from(bytes, b => b.toString(16).padStart(2, "0")).join(""); };
export const observationRow = (o: CanonicalObservation) => field(o.source) + i(o.latitudeE6, 8) + i(o.longitudeE6, 8) + u(o.observedAt, 8) + u(o.rainfallMm, 8) + field(o.unit) + field(o.freshness);
export const encodeEvidence = (observations: CanonicalObservation[]) => {
  const rows = observations.map(observationRow).sort((a, b) => a < b ? -1 : a > b ? 1 : 0);
  if (new Set(rows).size !== rows.length) throw new Error("duplicate evidence row");
  return "496e737572616e63654576616c7561746f722e45766964656e63652e7631" + u(BigInt(rows.length), 4) + rows.join("");
};
export const evidenceDigest = (observations: CanonicalObservation[]) => keccak256(`0x${encodeEvidence(observations)}` as `0x${string}`);
export const hexBytes = (hex: string) => toHex(new TextEncoder().encode(hex));
