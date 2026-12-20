package com.kanban.backend.dto;

import java.time.LocalDateTime;

/** One card as React sees it. */
public record CardDto(
        Long id,
        Long columnId,
        String title,
        String description,
        Integer sortOrder,
        Long assigneeId,
        String assigneeName,
        LocalDateTime updatedAt) {
}
