package com.kanban.backend.controller;

import com.kanban.backend.dto.UserDto;
import com.kanban.backend.repository.UserRepository;
import org.springframework.data.domain.Sort;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

import java.util.List;

/** Users list (for the "assign to" dropdown) and the logged-in user. */
@RestController
@RequestMapping("/api/users")
public class UserController {

    private final UserRepository users;

    public UserController(UserRepository users) {
        this.users = users;
    }

    @GetMapping
    public List<UserDto> all() {
        return users.findAll(Sort.by("username")).stream()
                .map(u -> new UserDto(u.getId(), u.getUsername()))
                .toList();
    }

    @GetMapping("/me")
    public UserDto me(Authentication auth) {
        return users.findByUsername(auth.getName())
                .map(u -> new UserDto(u.getId(), u.getUsername()))
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Unknown user"));
    }
}
