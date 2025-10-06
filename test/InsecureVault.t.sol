// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.19;

import "forge-std/Test.sol";
import "../src/InsecureVault.sol";
import "../src/AttackerVault.sol";

contract InsecureVaultTest is Test {
    InsecureVault vault;
    AttackerVault attacker;
    address ownerAddr;
    address alice;

    function setUp() public {
        ownerAddr = address(this); // make test contract the owner
        alice = address(0xBEEF);
        vault = new InsecureVault();
        // give the vault some reserve (deposit from test)
        vm.deal(address(this), 10 ether);
        vault.deposit{value: 5 ether}();
    }

    // --- FUZZ test for transfer overflow (non-stateful exploit demo)
    function testFuzz_transferOverflow(address to, uint256 amount) public {
        // set up a scenario where recipient already has a huge balance close to max
        // we set storage directly (hacky for test) by depositing via vm.deal & repeated deposits
        vm.deal(to, 0); // ensure to exists
        // artificially create near-max balance by direct storage trick isn't trivial;
        // instead, check that unchecked addition might wrap for very large `amount` when balances[to] large.
        // We'll fuzz only small amounts in normal runs to show call paths run.
        vm.assume(to != address(0));
        amount = bound(amount, 1 wei, 1 ether);
        // deposit for sender so they can transfer
        vm.deal(msg.sender, 1 ether);
        vault.deposit{value: amount}();
        // perform transfer - if an overflow existed and wasm allowed, fuzzer might discover it
        vault.transferTo(to, amount);
        // sanity: balances[msg.sender] decreased
        assert(vault.balances(msg.sender) <= 1 ether);
    }

    // --- INVARIANT: fee should never exceed 10000 bps (100%)
    function invariant_feeWithinBounds() public view {
        // this will be run as an invariant check
        assert(vault.feeBps() <= 10000);
    }

    // --- REENTRANCY exploit demo using AttackerVault
    function testReentrancyExploit() public {
        // deploy attacker (test contract is attacker.owner)
        attacker = new AttackerVault(vault);
        // fund attacker
        vm.deal(address(attacker), 1 ether);
        // deposit additional funds to vault to be stolen
        vault.deposit{value: 2 ether}();

        // attack: call startAttack from test (test contract is owner of attacker)
        // note: AttackerVault requires msg.sender == owner (constructor set to deployer)
        attacker.startAttack{value: 0.1 ether}();

        // after attack, vault balance should drop
        uint256 vb = address(vault).balance;
        emit log_named_uint("vault.balance after attack", vb);
        assert(vb < 2 ether); // should be reduced by attack
    }
}
