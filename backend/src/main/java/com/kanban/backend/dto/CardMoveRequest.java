package com.kanban.backend.dto;

import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;

/** Body of PUT /api/cards/{id}/move: target column and position (0 = top). */
public record CardMoveRequest(@NotNull Long columnId, @NotNull @Min(0) Integer position) {
}
