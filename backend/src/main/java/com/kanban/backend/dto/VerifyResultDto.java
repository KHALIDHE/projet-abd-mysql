package com.kanban.backend.dto;

/**
 * Result of the verify_card_ledger stored procedure.
 * full = every row was checked; otherwise only the rows added since the last successful check.
 */
public record VerifyResultDto(boolean valid, boolean full, long verifiedRows, long totalRows, String message) {
}
