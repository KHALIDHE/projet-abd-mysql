package com.kanban.backend.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/** Body of PUT /api/cards/{id}: edit title and description. */
public record CardUpdateRequest(
        @NotBlank @Size(max = 200) String title,
        @Size(max = 2000) String description) {
}
