package com.kanban.backend.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/** Body of POST /api/boards. */
public record BoardRequest(@NotBlank @Size(max = 100) String name) {
}
