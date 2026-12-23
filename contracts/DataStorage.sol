// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title Proof of origin for watermarked audio files
/// @notice Rewritten from assets/contract_abi.json: the source deployed in 2025 was lost.
contract DataStorage {
    struct DataRecord {
        string dataHash;
        string textData;
        address owner;
        uint256 timestamp;
    }

    mapping(address => DataRecord[]) private records;

    event DataStored(address indexed owner, string dataHash, string textData, uint256 timestamp);

    function storeData(string memory _dataHash, string memory _textData) public {
        records[msg.sender].push(DataRecord(_dataHash, _textData, msg.sender, block.timestamp));
        emit DataStored(msg.sender, _dataHash, _textData, block.timestamp);
    }

    function getData(address user) public view returns (DataRecord[] memory) {
        return records[user];
    }
}
