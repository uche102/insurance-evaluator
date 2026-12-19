import sys, pathlib, unittest, json
sys.path.insert(0, str(pathlib.Path(__file__).parent))
from keccak import keccak256

def _field(value):
    raw = value.encode("utf-8")
    return len(raw).to_bytes(4, "big") + raw

def _row(item):
    return (_field(item["source"])+int(item["latitudeE6"]).to_bytes(8,"big",signed=True)+int(item["longitudeE6"]).to_bytes(8,"big",signed=True)+int(item["observedAt"]).to_bytes(8,"big")+int(item["rainfallMm"]).to_bytes(8,"big")+_field(item["unit"])+_field(item["freshness"]))

class KeccakVectors(unittest.TestCase):
    def test_empty(self): self.assertEqual(keccak256(b"").hex(), "c5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470")
    def test_abc(self): self.assertEqual(keccak256(b"abc").hex(), "4e03657aea45a94fc7d47ba826c8d667c0d1e6e33a64a036ec44f58fa12d6c45")
    def test_shared_evidence_vector_and_reverse_order(self):
        vector=json.loads((pathlib.Path(__file__).parent.parent/"shared/evidence-vectors.json").read_text())
        rows=sorted(_row(item) for item in vector["observations"])
        encoded=b"InsuranceEvaluator.Evidence.v1"+len(rows).to_bytes(4,"big")+b"".join(rows)
        self.assertEqual("0x"+encoded.hex(), vector["serializedHex"])
        self.assertEqual("0x"+keccak256(encoded).hex(), vector["digest"])
        self.assertEqual(encoded, b"InsuranceEvaluator.Evidence.v1"+len(rows).to_bytes(4,"big")+b"".join(sorted(reversed(rows))))

if __name__ == "__main__": unittest.main()
