import ast
import pathlib
import unittest


SOURCE = pathlib.Path(__file__).with_name("claim_evaluator.py")


class EvaluationOnlyContractTests(unittest.TestCase):
    def setUp(self):
        self.tree = ast.parse(SOURCE.read_text())
        self.contract = next(
            node for node in self.tree.body
            if isinstance(node, ast.ClassDef) and node.name == "ClaimEvaluator"
        )

    def test_constructor_has_no_deployment_addresses(self):
        init = next(node for node in self.contract.body if isinstance(node, ast.FunctionDef) and node.name == "__init__")
        self.assertEqual(len(init.args.args), 1)

    def test_evaluation_path_has_no_evm_settlement_call(self):
        source = SOURCE.read_text()
        self.assertNotIn("contract_interface", source)
        self.assertNotIn("receiveGenLayerDecision", source)
        self.assertNotIn(".emit()", source)

    def test_evaluation_path_labels_policy_as_unverified(self):
        self.assertIn('policy["provenance"] = "unverified-evaluation-input"', SOURCE.read_text())


if __name__ == "__main__":
    unittest.main()
