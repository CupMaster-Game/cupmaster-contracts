// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import { IERC20 } from '@openzeppelin/contracts/token/ERC20/IERC20.sol';
import { ECDSA } from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import { MessageHashUtils } from "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";

contract CupMasterGame is ReentrancyGuard, Pausable, AccessControl {
    bytes32 public constant PAUSER_ROLE = keccak256("PAUSER_ROLE");
    bytes32 public constant SIGNER_ROLE = keccak256("SIGNER_ROLE");
    bytes32 public immutable SEED;
    address public constant NATIVE_TOKEN_ADDRESS = 0xEeeeeEeeeEeEeeEeEeEeeEEEeeeeEeeeeeeeEEeE;

    // itemTypeId => paymentToken => price
    mapping(uint256 => mapping(address => uint256)) public priceByItem;
    // actionId => used (replay protection for deposit/claim)
    mapping(uint256 => bool) public usedActions;

    event ItemBought(uint256 indexed itemTypeId, address indexed buyer, address paymentToken, uint256 price);
    event Deposited(uint256 indexed actionId, address indexed player, address paymentToken, uint256 amount);
    event Claimed(uint256 indexed actionId, address indexed player, address paymentToken, uint256 amount);
    event GameLog(address indexed player, string name, int256 param1, int256 param2, string param3, string param4);

    constructor(address defaultAdmin, bytes32 seed) {
        _grantRole(DEFAULT_ADMIN_ROLE, defaultAdmin);
        _grantRole(SIGNER_ROLE, defaultAdmin);
        _grantRole(PAUSER_ROLE, defaultAdmin);
        SEED = seed;
    }

    function buy(uint256 itemTypeId, address paymentToken) public payable nonReentrant whenNotPaused {
        uint256 price = priceByItem[itemTypeId][paymentToken];
        require(price > 0, "Token not supported");
        if (paymentToken == NATIVE_TOKEN_ADDRESS) {
            require(msg.value >= price, "Insufficient payment");
        } else {
            IERC20(paymentToken).transferFrom(msg.sender, address(this), price);
        }
        emit ItemBought(itemTypeId, msg.sender, paymentToken, price);
    }

    function deposit(
        uint256 actionId,
        address paymentToken,
        uint256 amount,
        bytes memory signature
    ) public payable nonReentrant whenNotPaused {
        require(!usedActions[actionId], "Action already used");
        bytes32 hash = keccak256(abi.encodePacked(SEED, keccak256("deposit"), actionId, msg.sender, paymentToken, amount));
        hash = MessageHashUtils.toEthSignedMessageHash(hash);
        (address signer, ECDSA.RecoverError error, ) = ECDSA.tryRecover(hash, signature);
        require(error == ECDSA.RecoverError.NoError && hasRole(SIGNER_ROLE, signer), "Invalid signature");

        usedActions[actionId] = true;
        if (paymentToken == NATIVE_TOKEN_ADDRESS) {
            require(msg.value >= amount, "Insufficient payment");
        } else {
            IERC20(paymentToken).transferFrom(msg.sender, address(this), amount);
        }
        emit Deposited(actionId, msg.sender, paymentToken, amount);
    }

    function claim(
        uint256 actionId,
        address paymentToken,
        uint256 amount,
        bytes memory signature
    ) public nonReentrant whenNotPaused {
        require(!usedActions[actionId], "Action already used");
        bytes32 hash = keccak256(abi.encodePacked(SEED, keccak256("claim"), actionId, msg.sender, paymentToken, amount));
        hash = MessageHashUtils.toEthSignedMessageHash(hash);
        (address signer, ECDSA.RecoverError error, ) = ECDSA.tryRecover(hash, signature);
        require(error == ECDSA.RecoverError.NoError && hasRole(SIGNER_ROLE, signer), "Invalid signature");

        usedActions[actionId] = true;
        if (paymentToken == NATIVE_TOKEN_ADDRESS) {
            (bool result, ) = msg.sender.call{value: amount}("");
            require(result, "Transfer failed");
        } else {
            IERC20(paymentToken).transfer(msg.sender, amount);
        }
        emit Claimed(actionId, msg.sender, paymentToken, amount);
    }

    function log(
        string memory name,
        int256 param1,
        int256 param2,
        string memory param3,
        string memory param4
    ) public {
        emit GameLog(msg.sender, name, param1, param2, param3, param4);
    }

    // ----- Admin functions -----

    function setPrice(uint256 itemTypeId, address paymentToken, uint256 price) public onlyRole(DEFAULT_ADMIN_ROLE) {
        priceByItem[itemTypeId][paymentToken] = price;
    }

    function withdraw(
        address to,
        address _token,
        uint256 _amount
    ) public onlyRole(DEFAULT_ADMIN_ROLE) returns (bool success) {
        if (_token == NATIVE_TOKEN_ADDRESS) {
            (bool result, ) = to.call{value: _amount}("");
            return result;
        }
        IERC20(_token).transfer(to, _amount);
        return true;
    }

    function pause() public onlyRole(PAUSER_ROLE) {
        _pause();
    }

    function unpause() public onlyRole(PAUSER_ROLE) {
        _unpause();
    }
}
