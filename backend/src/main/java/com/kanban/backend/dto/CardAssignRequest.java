package com.kanban.backend.dto;

/** Body of PUT /api/cards/{id}/assign. assigneeId null = unassign. */
public record CardAssignRequest(Long assigneeId) {
}
