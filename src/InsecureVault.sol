// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.19;

/// @notice Minimal vault with multiple subtle vulnerabilities for auditing practice.
contract InsecureVault {
    address public owner;
    address public admin;
    uint256 public feeBps; // basis points, 10000 == 100%
    mapping(address => uint256) public balances;

    event Deposit(address indexed who, uint256 amount);
    event Withdraw(address indexed who, uint256 amount);
    event Transfer(address indexed from, address indexed to, uint256 amount);
    event AdminSet(address admin);
    event FeeSet(uint256 bps);
    event EmergencySweep(address to, uint256 amount);

    constructor() {
        owner = msg.sender;
        feeBps = 100; // 1% default
    }

    // accept direct ETH
    receive() external payable {
        balances[msg.sender] += msg.value;
        emit Deposit(msg.sender, msg.value);
    }

    function deposit() external payable {
        balances[msg.sender] += msg.value;
        emit Deposit(msg.sender, msg.value);
    }

    /// BUG 1: external call BEFORE state update -> reentrancy possible
    function withdraw(uint256 amount) external {
        require(balances[msg.sender] >= amount, "insufficient");
        uint256 fee = (amount * feeBps) / 10000;
        uint256 toSend = amount - fee;
        // EXTERNAL CALL first (vulnerable ordering)
        (bool ok, ) = payable(msg.sender).call{value: toSend}("");
        require(ok, "send failed");
        // state update after external call -> reentrancy exploit possible
        balances[msg.sender] -= amount;
        emit Withdraw(msg.sender, amount);
    }

    /// BUG 2: unchecked arithmetic -> possible overflow attack (intentional)
    function transferTo(address to, uint256 amount) external {
        require(balances[msg.sender] >= amount, "insufficient");
        balances[msg.sender] -= amount;
        unchecked { // intentionally used to create risk
            balances[to] += amount;
        }
        emit Transfer(msg.sender, to, amount);
    }

    /// BUG 3: uses tx.origin for auth (bad practice / exploitable in some flows)
    function setAdmin(address _admin) external {
        require(tx.origin == owner, "not owner"); // insecure check
        admin = _admin;
        emit AdminSet(_admin);
    }

    /// BUG 4: no sanity checks on fee -> can be set to 10000 (100%) or larger by owner
    function setFee(uint256 bps) external {
        require(msg.sender == owner, "only owner");
        feeBps = bps;
        emit FeeSet(bps);
    }

    /// BUG 5: emergencySweep restricted to admin, but admin may be tricked via tx.origin issues
    function emergencySweep() external {
        require(msg.sender == admin, "only admin");
        uint256 bal = address(this).balance;
        payable(admin).transfer(bal);
        emit EmergencySweep(admin, bal);
    }

    /// Helper for tests
    function contractBalance() external view returns (uint256) {
        return address(this).balance;
    }
}
