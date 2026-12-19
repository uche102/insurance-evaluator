// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface IERC20 { function transfer(address to, uint256 amount) external returns (bool); function transferFrom(address from, address to, uint256 amount) external returns (bool); }

library CheckedCast {
    function toUint32(uint256 value) internal pure returns (uint32) {
        require(value <= type(uint32).max, "uint32 overflow");
        return uint32(value);
    }
    function toUint64(uint256 value) internal pure returns (uint64) {
        require(value <= type(uint64).max, "uint64 overflow");
        return uint64(value);
    }
    function toInt64(int256 value) internal pure returns (int64) {
        require(value >= type(int64).min && value <= type(int64).max, "int64 overflow");
        return int64(value);
    }
}

library SafeToken {
    function transfer(IERC20 token, address to, uint256 amount) internal {
        (bool ok, bytes memory data) = address(token).call(abi.encodeCall(IERC20.transfer, (to, amount)));
        require(ok && (data.length == 0 || abi.decode(data, (bool))), "token transfer failed");
    }
    function transferFrom(IERC20 token, address from, address to, uint256 amount) internal {
        (bool ok, bytes memory data) = address(token).call(abi.encodeCall(IERC20.transferFrom, (from, to, amount)));
        require(ok && (data.length == 0 || abi.decode(data, (bool))), "token transferFrom failed");
    }
}

abstract contract ReentrancyGuard { uint256 private locked = 1; modifier nonReentrant() { require(locked == 1, "reentrant"); locked = 2; _; locked = 1; } }

contract InsurancePolicyManager {
    enum Status { ACTIVE, EXPIRED, CLAIMED, PAUSED }
    struct Policy { address holder; int256 latitudeE6; int256 longitudeE6; uint64 start; uint64 end; uint64 measurementSeconds; uint256 thresholdMm; uint256 coverage; bytes32 allowedSourcesDigest; uint32 version; Status status; }
    bytes32 public constant POLICY_DOMAIN = keccak256("InsuranceEvaluator.Policy.v1");
    uint256 public nextPolicyId = 1;
    mapping(uint256 => Policy) public policies;
    mapping(address => uint256[]) public ownedPolicies;
    address public immutable admin;
    bool public paused;
    event PolicyCreated(uint256 indexed id, address indexed holder, uint256 coverage, bytes32 policyDigest);
    event PolicyExpired(uint256 indexed id);
    event PolicyClaimed(uint256 indexed id);
    event Paused(bool value);
    modifier onlyAdmin() { require(msg.sender == admin, "not admin"); _; }
    modifier live() { require(!paused, "paused"); _; }
    constructor() { admin = msg.sender; }
    function setPaused(bool value) external onlyAdmin { paused = value; emit Paused(value); }
    function createPolicy(address holder, int256 lat, int256 lon, uint64 start, uint64 end, uint64 measurement, uint256 threshold, uint256 coverage, bytes32 allowedSourcesDigest) external onlyAdmin live returns (uint256 id) {
        require(holder != address(0) && start < end && measurement > 0 && coverage > 0, "invalid policy");
        id = nextPolicyId++;
        require(allowedSourcesDigest != bytes32(0), "sources required");
        policies[id] = Policy(holder, lat, lon, start, end, measurement, threshold, coverage, allowedSourcesDigest, 1, Status.ACTIVE);
        ownedPolicies[holder].push(id);
        emit PolicyCreated(id, holder, coverage, policyDigest(id));
    }
    function expire(uint256 id) external { Policy storage p = policies[id]; require(p.holder != address(0) && block.timestamp > p.end, "not expired"); require(p.status == Status.ACTIVE, "not active"); p.status = Status.EXPIRED; emit PolicyExpired(id); }
    function markClaimed(uint256 id) external onlyAdmin { Policy storage p = policies[id]; require(p.status == Status.ACTIVE, "not active"); p.status = Status.CLAIMED; emit PolicyClaimed(id); }
    function policyDigest(uint256 id) public view returns (bytes32) { Policy memory p = policies[id]; return keccak256(abi.encode(POLICY_DOMAIN, block.chainid, address(this), id, p.version, p.holder, p.latitudeE6, p.longitudeE6, p.start, p.end, p.measurementSeconds, p.thresholdMm, p.coverage, p.allowedSourcesDigest)); }
    function getPolicy(uint256 id) external view returns (Policy memory) { return policies[id]; }
    function policyHolder(uint256 id) external view returns (address) { return policies[id].holder; }
    function policyCoordinates(uint256 id) external view returns (int256, int256) { return (policies[id].latitudeE6, policies[id].longitudeE6); }
    function policyCoverage(uint256 id) external view returns (uint64, uint64, uint64, uint256, uint256, bytes32, uint32, Status) { Policy memory p=policies[id]; return (p.start,p.end,p.measurementSeconds,p.thresholdMm,p.coverage,p.allowedSourcesDigest,p.version,p.status); }
    /// The packed representation is unambiguous: the domain and fixed-width count
    /// are followed by a uint32 length and exactly that many bytes for every source.
    /// This deliberately remains byte-compatible with the GenLayer implementation.
    function sourceListDigest(string[] calldata sources) external pure returns (bytes32) {
        bytes memory packed = abi.encodePacked(bytes("InsuranceEvaluator.Sources.v1"), CheckedCast.toUint32(sources.length));
        for (uint256 i; i < sources.length; i++) {
            bytes memory source = bytes(sources[i]);
            packed = abi.encodePacked(packed, CheckedCast.toUint32(source.length), source);
        }
        return keccak256(packed);
    }
}

contract InsuranceClaimsRegistry {
    using SafeToken for IERC20;
    enum Decision { NONE, APPROVED, REJECTED, INSUFFICIENT_EVIDENCE }
    struct Claim { uint256 policyId; address claimant; bytes32 requestId; bytes32 evidenceHash; bytes32 decisionDigest; uint256 payout; uint64 expiry; uint32 policyVersion; Decision decision; bool paid; }
    bytes32 public constant DECISION_DOMAIN = keccak256("InsuranceEvaluator.Decision.v1");
    InsurancePolicyManager public immutable policies;
    address public immutable evaluatorGhost;
    address public immutable admin;
    address public payoutVault;
    bool public paused;
    mapping(bytes32 => Claim) public claims;
    mapping(uint256 => bytes32) public policyClaim;
    mapping(bytes32 => bool) public consumedDecisionDigests;
    event ClaimRegistered(bytes32 indexed id, uint256 indexed policyId, bytes32 requestId);
    event DecisionFinalized(bytes32 indexed id, uint256 indexed policyId, Decision decision, uint256 payout, bytes32 digest, bytes32 evidenceHash, uint64 expiry, uint32 policyVersion);
    event PayoutVaultChanged(address indexed previousVault, address indexed newVault);
    event Paused(bool value);
    modifier onlyAdmin() { require(msg.sender == admin, "not admin"); _; }
    modifier live() { require(!paused, "paused"); _; }
    constructor(address policyManager, address ghost) { require(policyManager != address(0) && ghost != address(0), "zero address"); policies = InsurancePolicyManager(policyManager); evaluatorGhost = ghost; admin = msg.sender; }
    function setPaused(bool value) external onlyAdmin { paused = value; emit Paused(value); }
    function setPayoutVault(address vault) external onlyAdmin { require(vault != address(0), "zero address"); address previous = payoutVault; payoutVault = vault; emit PayoutVaultChanged(previous, vault); }
    function registerClaim(bytes32 id, uint256 policyId, bytes32 requestId) external live {
        InsurancePolicyManager.Policy memory p = policies.getPolicy(policyId);
        require(msg.sender == p.holder, "not holder");
        require(p.status == InsurancePolicyManager.Status.ACTIVE && block.timestamp <= p.end, "invalid policy");
        require(id != bytes32(0) && requestId != bytes32(0) && claims[id].policyId == 0 && policyClaim[policyId] == bytes32(0), "duplicate");
        claims[id] = Claim(policyId, msg.sender, requestId, bytes32(0), bytes32(0), 0, 0, 0, Decision.NONE, false);
        policyClaim[policyId] = id;
        emit ClaimRegistered(id, policyId, requestId);
    }
    function decisionDigest(bytes32 claimId, uint256 policyId, uint32 version, address holder, int256 lat, int256 lon, Decision decision, uint256 payout, bytes32 evidenceHash, uint64 expiry) public view returns (bytes32) {
        return keccak256(abi.encode(DECISION_DOMAIN, block.chainid, address(this), evaluatorGhost, claimId, policyId, version, holder, lat, lon, decision, payout, evidenceHash, expiry));
    }
    function _evidenceRow(string calldata source, int256 latitude, int256 longitude, uint256 observedAt, uint256 rainfall, string calldata unit, string calldata freshness) internal pure returns (bytes memory) {
        bytes memory sourceBytes = bytes(source); bytes memory unitBytes = bytes(unit); bytes memory freshnessBytes = bytes(freshness);
        return abi.encodePacked(CheckedCast.toUint32(sourceBytes.length), sourceBytes, CheckedCast.toInt64(latitude), CheckedCast.toInt64(longitude), CheckedCast.toUint64(observedAt), CheckedCast.toUint64(rainfall), CheckedCast.toUint32(unitBytes.length), unitBytes, CheckedCast.toUint32(freshnessBytes.length), freshnessBytes);
    }
    function _bytesLess(bytes memory left, bytes memory right) internal pure returns (bool) {
        uint256 length = left.length < right.length ? left.length : right.length;
        for (uint256 i; i < length; i++) { if (left[i] < right[i]) return true; if (left[i] > right[i]) return false; }
        return left.length < right.length;
    }
    function evidenceDigest(string[] calldata sources, int256[] calldata latitudes, int256[] calldata longitudes, uint256[] calldata observedAt, uint256[] calldata rainfall, string[] calldata units, string[] calldata freshness) external pure returns (bytes32) {
        require(sources.length == latitudes.length && sources.length == longitudes.length && sources.length == observedAt.length && sources.length == rainfall.length && sources.length == units.length && sources.length == freshness.length, "length mismatch");
        // Every dynamic value has a uint32 byte length, while all numeric fields
        // have fixed widths. This is the exact canonical GenLayer byte format.
        bytes memory packed = abi.encodePacked(bytes("InsuranceEvaluator.Evidence.v1"), CheckedCast.toUint32(sources.length));
        bytes memory previous;
        for (uint256 i; i < sources.length; i++) {
            bytes memory row = _evidenceRow(sources[i], latitudes[i], longitudes[i], observedAt[i], rainfall[i], units[i], freshness[i]);
            require(i == 0 || _bytesLess(previous, row), "evidence order");
            packed = abi.encodePacked(packed, row); previous = row;
        }
        return keccak256(packed);
    }
    function receiveGenLayerDecision(bytes32 claimId, uint256 policyId, address holder, int256 lat, int256 lon, uint32 version, Decision decision, uint256 payout, bytes32 evidenceHash, uint64 expiry) external live {
        require(msg.sender == evaluatorGhost, "not evaluator ghost");
        require(decision != Decision.NONE && evidenceHash != bytes32(0), "invalid decision");
        Claim storage c = claims[claimId]; require(c.policyId == policyId && c.decision == Decision.NONE, "invalid claim");
        InsurancePolicyManager.Policy memory p = policies.getPolicy(policyId);
        require(holder == p.holder && lat == p.latitudeE6 && lon == p.longitudeE6 && version == p.version, "policy mismatch");
        require(p.status == InsurancePolicyManager.Status.ACTIVE && expiry > block.timestamp, "stale decision");
        require(decision == Decision.APPROVED ? payout > 0 && payout <= p.coverage : payout == 0, "payout bounds");
        bytes32 digest = decisionDigest(claimId, policyId, version, holder, lat, lon, decision, payout, evidenceHash, expiry);
        require(!consumedDecisionDigests[digest], "replayed decision");
        consumedDecisionDigests[digest] = true;
        c.evidenceHash = evidenceHash; c.decisionDigest = digest; c.payout = payout; c.expiry = expiry; c.policyVersion = version; c.decision = decision;
        emit DecisionFinalized(claimId, policyId, decision, payout, digest, evidenceHash, expiry, version);
    }
    function getClaimPayoutData(bytes32 id) external view returns (uint256 policyId, uint256 payout, uint64 expiry, Decision decision, bool paid) {
        Claim memory c = claims[id];
        return (c.policyId, c.payout, c.expiry, c.decision, c.paid);
    }
    function markPaid(bytes32 id) external { require(msg.sender == payoutVault, "not vault"); Claim storage c = claims[id]; require(c.decision == Decision.APPROVED && !c.paid && c.expiry >= block.timestamp, "not payable"); c.paid = true; }
}

contract InsurancePayoutVault is ReentrancyGuard {
    using SafeToken for IERC20;
    IERC20 public immutable token; InsuranceClaimsRegistry public immutable registry; address public immutable admin; bool public paused;
    event Payout(uint256 indexed policyId, bytes32 indexed claimId, address indexed holder, uint256 amount);
    event Paused(bool value);
    constructor(address tokenAddress, address registryAddress) { require(tokenAddress != address(0) && registryAddress != address(0), "zero address"); token = IERC20(tokenAddress); registry = InsuranceClaimsRegistry(registryAddress); admin = msg.sender; }
    modifier onlyAdmin() { require(msg.sender == admin, "not admin"); _; }
    function setPaused(bool value) external onlyAdmin { paused = value; emit Paused(value); }
    function fund(uint256 amount) external { SafeToken.transferFrom(token, msg.sender, address(this), amount); }
    function payout(bytes32 claimId) external nonReentrant {
        require(!paused, "paused");
        (uint256 policyId, uint256 amount, uint64 expiry, InsuranceClaimsRegistry.Decision decision, bool paid) = registry.getClaimPayoutData(claimId);
        require(decision == InsuranceClaimsRegistry.Decision.APPROVED && !paid && expiry >= block.timestamp, "not payable");
        InsurancePolicyManager.Policy memory p = registry.policies().getPolicy(policyId);
        require(p.status == InsurancePolicyManager.Status.ACTIVE && amount <= p.coverage, "invalid policy");
        registry.markPaid(claimId);
        SafeToken.transfer(token, p.holder, amount);
        emit Payout(policyId, claimId, p.holder, amount);
    }
}
