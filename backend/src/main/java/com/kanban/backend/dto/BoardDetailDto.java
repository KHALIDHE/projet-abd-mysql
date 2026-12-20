package com.kanban.backend.dto;

import java.util.List;

/** A full board: its columns, each with its cards. */
public record BoardDetailDto(Long id, String name, List<ColumnDto> columns) {
}
