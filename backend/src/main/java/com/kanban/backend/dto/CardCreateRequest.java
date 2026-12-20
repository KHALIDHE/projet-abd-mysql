package com.kanban.backend.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/** Body of POST /api/boards/{boardId}/cards. assigneeId is optional. */
public record CardCreateRequest(
        @NotNull Long columnId,
        @NotBlank @Size(max = 200) String title,
        @Size(max = 2000) String description,
        Long assigneeId) {
}
