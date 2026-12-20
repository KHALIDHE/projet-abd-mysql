package com.kanban.backend.dto;

/** Returned after login or register: the JWT token React must send on every request. */
public record AuthResponse(String token, String username) {
}
