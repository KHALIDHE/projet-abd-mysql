package com.kanban.backend.repository;

import com.kanban.backend.entity.Board;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public interface BoardRepository extends JpaRepository<Board, Long> {

    List<Board> findByOwnerId(Long ownerId);

    /** The board and its owner in ONE query (used for the ownership check). */
    @EntityGraph(attributePaths = "owner")
    Optional<Board> findWithOwnerById(Long id);
}
