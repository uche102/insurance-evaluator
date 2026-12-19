// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;
import "forge-std/Test.sol";
import "../src/Insurance.sol";

contract MockToken { mapping(address => uint256) public balanceOf; function mint(address a, uint256 n) external { balanceOf[a] += n; } function transfer(address a, uint256 n) external returns (bool) { require(balanceOf[msg.sender] >= n); balanceOf[msg.sender] -= n; balanceOf[a] += n; return true; } function transferFrom(address f, address t, uint256 n) external returns (bool) { require(balanceOf[f] >= n); balanceOf[f] -= n; balanceOf[t] += n; return true; } }

contract ReentrantToken {
    mapping(address => uint256) public balanceOf;
    address public callbackTarget;
    bytes32 public callbackClaim;
    uint256 public callbackAttempts;
    function mint(address a, uint256 n) external { balanceOf[a] += n; }
    function configure(address target, bytes32 claim) external { callbackTarget = target; callbackClaim = claim; }
    function transfer(address a, uint256 n) external returns (bool) {
        require(balanceOf[msg.sender] >= n);
        balanceOf[msg.sender] -= n; balanceOf[a] += n;
        if (callbackTarget != address(0)) {
            callbackAttempts++;
            // The vault's nonReentrant guard must reject this callback. Ignore
            // the failed nested call so the legitimate outer transfer can finish.
            (bool ignored, ) = callbackTarget.call(abi.encodeWithSignature("payout(bytes32)", callbackClaim));
            ignored;
        }
        return true;
    }
    function transferFrom(address f, address t, uint256 n) external returns (bool) {
        require(balanceOf[f] >= n);
        balanceOf[f] -= n; balanceOf[t] += n; return true;
    }
}

contract InsuranceTest is Test {
    InsurancePolicyManager pm; InsuranceClaimsRegistry cr; InsurancePayoutVault vault; MockToken token;
    address farmer = address(7); address ghost = address(8); bytes32 id = keccak256("claim"); bytes32 request = keccak256("request");
    function setUp() public { pm = new InsurancePolicyManager(); cr = new InsuranceClaimsRegistry(address(pm), ghost); token = new MockToken(); vault = new InsurancePayoutVault(address(token), address(cr)); cr.setPayoutVault(address(vault)); pm.createPolicy(farmer, 6000000, 3000000, uint64(block.timestamp - 1), uint64(block.timestamp + 1 days), 86400, 100, 1000, keccak256("sources")); token.mint(address(vault), 1000); vm.prank(farmer); cr.registerClaim(id, 1, request); }
    function finalize(InsuranceClaimsRegistry.Decision d, uint256 amount) internal { bytes32 evidence = keccak256("evidence"); vm.prank(ghost); cr.receiveGenLayerDecision(id, 1, farmer, 6000000, 3000000, 1, d, amount, evidence, uint64(block.timestamp + 1 hours)); }
    function testFundingTransfersTokens() public { token.mint(address(this), 250); vault.fund(250); assertEq(token.balanceOf(address(vault)), 1250); }
    function testEvidenceDigestEncodingVector() public {
        string[] memory sources = new string[](1); sources[0] = "source-a";
        int256[] memory lats = new int256[](1); lats[0] = 6000000;
        int256[] memory lons = new int256[](1); lons[0] = 3000000;
        uint256[] memory observed = new uint256[](1); observed[0] = 1700000000;
        uint256[] memory rainfall = new uint256[](1); rainfall[0] = 120;
        string[] memory units = new string[](1); units[0] = "mm";
        string[] memory freshness = new string[](1); freshness[0] = "fresh";
        assertEq(cr.evidenceDigest(sources, lats, lons, observed, rainfall, units, freshness), 0xdd8c094992053a6538439d2f3dd73e2a9648b09394bf6ffe4c47d117733e4bb1);
    }
    function testRejectedCannotPayout() public { finalize(InsuranceClaimsRegistry.Decision.REJECTED, 0); vm.expectRevert(); vault.payout(id); }
    function testApprovedPaysOnce() public { finalize(InsuranceClaimsRegistry.Decision.APPROVED, 1000); vault.payout(id); assertEq(token.balanceOf(farmer), 1000); vm.expectRevert(); vault.payout(id); }
    function testOverpayRejected() public { vm.expectRevert(); finalize(InsuranceClaimsRegistry.Decision.APPROVED, 1001); }
    function testNonGhostRejected() public { vm.prank(address(99)); vm.expectRevert(); cr.receiveGenLayerDecision(id, 1, farmer, 6000000, 3000000, 1, InsuranceClaimsRegistry.Decision.APPROVED, 1, keccak256("e"), uint64(block.timestamp + 1 hours)); }
    function testReplayRejected() public { finalize(InsuranceClaimsRegistry.Decision.APPROVED, 1); vm.prank(ghost); vm.expectRevert(); cr.receiveGenLayerDecision(id, 1, farmer, 6000000, 3000000, 1, InsuranceClaimsRegistry.Decision.APPROVED, 1, keccak256("evidence"), uint64(block.timestamp + 1 hours)); }
    function testRejectedCannotCarryPayout() public { vm.expectRevert(); finalize(InsuranceClaimsRegistry.Decision.REJECTED, 1); }

    function testEvidenceDigestRejectsNarrowingOverflow() public {
        string[] memory sources = new string[](1); sources[0] = "source-a";
        int256[] memory lats = new int256[](1); lats[0] = int256(type(int64).max) + 1;
        int256[] memory lons = new int256[](1); lons[0] = 3000000;
        uint256[] memory observed = new uint256[](1); observed[0] = 1700000000;
        uint256[] memory rainfall = new uint256[](1); rainfall[0] = 120;
        string[] memory units = new string[](1); units[0] = "mm";
        string[] memory freshness = new string[](1); freshness[0] = "fresh";
        vm.expectRevert("int64 overflow");
        cr.evidenceDigest(sources, lats, lons, observed, rainfall, units, freshness);
    }

    function testMultiObservationDigestVectorAndCanonicalOrder() public {
        string[] memory sources = new string[](2); sources[0] = "alpha"; sources[1] = unicode"é🌧";
        int256[] memory lats = new int256[](2); lats[0] = type(int64).min; lats[1] = -1;
        int256[] memory lons = new int256[](2); lons[0] = type(int64).max; lons[1] = 1;
        uint256[] memory observed = new uint256[](2); observed[0] = 0; observed[1] = 1700000000;
        uint256[] memory rainfall = new uint256[](2); rainfall[0] = 0; rainfall[1] = type(uint64).max;
        string[] memory units = new string[](2); units[0] = ""; units[1] = unicode"毫米";
        string[] memory freshness = new string[](2); freshness[0] = unicode"新鮮"; freshness[1] = "fresh";
        assertEq(cr.evidenceDigest(sources, lats, lons, observed, rainfall, units, freshness), 0x717ec36ee81fda45bfdc513f7c6e0841f054e0f859d2f667f2f5991edf0e46b3);
        vm.expectRevert("evidence order");
        cr.evidenceDigest(_reverse(sources), _reverse(lats), _reverse(lons), _reverse(observed), _reverse(rainfall), _reverse(units), _reverse(freshness));
    }

    function _reverse(string[] memory value) private pure returns (string[] memory out) { out = new string[](value.length); for (uint256 i; i < value.length; i++) out[i] = value[value.length - 1 - i]; }
    function _reverse(int256[] memory value) private pure returns (int256[] memory out) { out = new int256[](value.length); for (uint256 i; i < value.length; i++) out[i] = value[value.length - 1 - i]; }
    function _reverse(uint256[] memory value) private pure returns (uint256[] memory out) { out = new uint256[](value.length); for (uint256 i; i < value.length; i++) out[i] = value[value.length - 1 - i]; }

    function testReentrantTokenCannotPayTwice() public {
        InsurancePolicyManager localPm = new InsurancePolicyManager();
        InsuranceClaimsRegistry localCr = new InsuranceClaimsRegistry(address(localPm), ghost);
        ReentrantToken reentrant = new ReentrantToken();
        InsurancePayoutVault localVault = new InsurancePayoutVault(address(reentrant), address(localCr));
        localCr.setPayoutVault(address(localVault));
        localPm.createPolicy(farmer, 6000000, 3000000, uint64(block.timestamp - 1), uint64(block.timestamp + 1 days), 86400, 100, 1000, keccak256("sources"));
        reentrant.mint(address(localVault), 1000);
        vm.prank(farmer); localCr.registerClaim(id, 1, request);
        bytes32 evidence = keccak256("reentrant-evidence");
        vm.prank(ghost); localCr.receiveGenLayerDecision(id, 1, farmer, 6000000, 3000000, 1, InsuranceClaimsRegistry.Decision.APPROVED, 1000, evidence, uint64(block.timestamp + 1 hours));
        reentrant.configure(address(localVault), id);
        localVault.payout(id);
        assertEq(reentrant.callbackAttempts(), 1);
        assertEq(reentrant.balanceOf(farmer), 1000);
        vm.expectRevert(); localVault.payout(id);
    }
}
