package com.kanban.backend.dto;

import java.time.LocalDateTime;

/**
 * One row of the card_ledger table (the tamper-evident history).
 * id is the block number; prevHash links it to the row before; hash is its own SHA-256 fingerprint.
 */
public record LedgerEntryDto(
        Long id,
        Long cardId,
        Long boardId,
        String action,
        String actor,
        String details,
        LocalDateTime createdAt,
        String prevHash,
        String hash) {
}
