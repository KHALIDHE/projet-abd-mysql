package com.kanban.backend.dto;

import java.util.List;

/** One column (To Do, In Progress, Done) with its cards in order. */
public record ColumnDto(Long id, String name, Integer sortOrder, List<CardDto> cards) {
}
