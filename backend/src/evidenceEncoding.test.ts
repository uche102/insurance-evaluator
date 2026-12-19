import { strict as assert } from "node:assert";
import { test } from "node:test";
import vector from "../../shared/evidence-vectors.json" with { type: "json" };
import { encodeEvidence, evidenceDigest, type CanonicalObservation } from "./evidenceEncoding.js";

const observations: CanonicalObservation[] = vector.observations.map((o) => ({source:o.source, latitudeE6:BigInt(o.latitudeE6), longitudeE6:BigInt(o.longitudeE6), observedAt:BigInt(o.observedAt), rainfallMm:BigInt(o.rainfallMm), unit:o.unit, freshness:o.freshness}));
test("shared evidence bytes and digest", () => { assert.equal(`0x${encodeEvidence(observations)}`, vector.serializedHex); assert.equal(evidenceDigest(observations), vector.digest); assert.equal(evidenceDigest([...observations].reverse()), vector.digest); });
test("duplicate rows and integer overflow are rejected", () => { assert.throws(() => evidenceDigest([observations[0], observations[0]])); assert.throws(() => evidenceDigest([{...observations[0], observedAt:2n ** 64n}])); assert.throws(() => evidenceDigest([{...observations[0], latitudeE6:2n ** 63n}])); });
