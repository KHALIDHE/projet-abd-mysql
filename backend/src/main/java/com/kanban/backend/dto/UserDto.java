package com.kanban.backend.dto;

/** A user as React sees it (never includes the password hash). */
public record UserDto(Long id, String username) {
}
