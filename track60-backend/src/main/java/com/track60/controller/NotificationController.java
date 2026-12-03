package com.track60.controller;

import com.track60.dto.ApiResponse;
import com.track60.exception.ApiException;
import com.track60.model.NotificationDocument;
import com.track60.repository.NotificationRepository;
import com.track60.security.ScopeValidator;
import io.swagger.v3.oas.annotations.tags.Tag;
import lombok.Data;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.*;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;

@RestController
@RequestMapping("/api/v1/notifications")
@RequiredArgsConstructor
@Tag(name = "Notificaciones")
public class NotificationController {

    private final NotificationRepository repository;
    private final ScopeValidator scope;

    @GetMapping
    public ApiResponse<List<NotificationDocument>> list() {
        var current = scope.currentUser();
        String uid = current.getUserId();
        List<NotificationDocument> docs = repository.findByTargetUserIdInOrderByCreatedAtDesc(
                List.of("ALL", uid));
        List<NotificationDocument> visible = new ArrayList<>();
        for (NotificationDocument doc : docs) {
            if (doc.getDismissedByUserIds() != null && doc.getDismissedByUserIds().contains(uid)) {
                continue;
            }
            boolean isReadForUser = doc.isLeida()
                    || (doc.getReadByUserIds() != null && doc.getReadByUserIds().contains(uid));
            doc.setLeida(isReadForUser);
            visible.add(doc);
        }
        return ApiResponse.ok(visible);
    }

    @PatchMapping("/{id}/read")
    public ApiResponse<Void> markRead(@PathVariable String id) {
        var current = scope.currentUser();
        String uid = current.getUserId();
        NotificationDocument doc = repository.findById(id)
                .orElseThrow(() -> ApiException.notFound("Notificación no encontrada"));
        if (doc.getReadByUserIds() == null) {
            doc.setReadByUserIds(new HashSet<>());
        }
        doc.getReadByUserIds().add(uid);
        if (uid.equals(doc.getTargetUserId())) {
            doc.setLeida(true);
        }
        repository.save(doc);
        return ApiResponse.ok(null, "Notificación marcada como leída");
    }

    @PatchMapping("/read-all")
    public ApiResponse<Void> markAllRead() {
        var current = scope.currentUser();
        String uid = current.getUserId();
        List<NotificationDocument> docs = repository.findByTargetUserIdInOrderByCreatedAtDesc(
                List.of("ALL", uid));
        List<NotificationDocument> toSave = new ArrayList<>();
        for (NotificationDocument doc : docs) {
            if (doc.getReadByUserIds() == null) {
                doc.setReadByUserIds(new HashSet<>());
            }
            boolean changed = doc.getReadByUserIds().add(uid);
            if (uid.equals(doc.getTargetUserId()) && !doc.isLeida()) {
                doc.setLeida(true);
                changed = true;
            }
            if (changed) {
                toSave.add(doc);
            }
        }
        if (!toSave.isEmpty()) {
            repository.saveAll(toSave);
        }
        return ApiResponse.ok(null, "Todas las notificaciones marcadas como leídas");
    }

    @PatchMapping("/dismiss-read")
    public ApiResponse<Void> dismissRead() {
        var current = scope.currentUser();
        String uid = current.getUserId();
        List<NotificationDocument> docs = repository.findByTargetUserIdInOrderByCreatedAtDesc(
                List.of("ALL", uid));
        List<NotificationDocument> toSave = new ArrayList<>();
        for (NotificationDocument doc : docs) {
            boolean isReadForUser = doc.isLeida()
                    || (doc.getReadByUserIds() != null && doc.getReadByUserIds().contains(uid));
            if (!isReadForUser) continue;
            if (doc.getDismissedByUserIds() == null) {
                doc.setDismissedByUserIds(new HashSet<>());
            }
            if (doc.getDismissedByUserIds().add(uid)) {
                toSave.add(doc);
            }
        }
        if (!toSave.isEmpty()) {
            repository.saveAll(toSave);
        }
        return ApiResponse.ok(null, "Notificaciones leídas ocultadas");
    }

    @PatchMapping("/{id}/dismiss")
    public ApiResponse<Void> dismiss(@PathVariable String id) {
        var current = scope.currentUser();
        String uid = current.getUserId();
        NotificationDocument doc = repository.findById(id)
                .orElseThrow(() -> ApiException.notFound("Notificación no encontrada"));
        if (doc.getDismissedByUserIds() == null) {
            doc.setDismissedByUserIds(new HashSet<>());
        }
        if (doc.getDismissedByUserIds().add(uid)) {
            repository.save(doc);
        }
        return ApiResponse.ok(null, "Notificación ocultada");
    }

    @PostMapping
    public ApiResponse<NotificationDocument> broadcast(@RequestBody BroadcastRequest req) {
        String target = (req.getUserId() != null && !req.getUserId().isBlank())
                ? req.getUserId().trim()
                : "ALL";
        if ("ALL".equalsIgnoreCase(target)) {
            scope.requireSuperAdmin();
        } else {
            scope.currentUser();
        }
        if (req.getTitle() == null || req.getTitle().isBlank() || req.getMessage() == null || req.getMessage().isBlank()) {
            throw ApiException.badRequest("Título y mensaje son obligatorios");
        }
        NotificationDocument doc = NotificationDocument.builder()
                .targetUserId(target)
                .plantId(req.getPlantId())
                .titulo(req.getTitle().trim())
                .mensaje(req.getMessage().trim())
                .tipo(req.getType() != null && !req.getType().isBlank() ? req.getType() : "INFO")
                .leida(false)
                .build();
        return ApiResponse.ok(repository.save(doc), "Comunicado emitido");
    }

    @DeleteMapping("/{id}")
    public ApiResponse<Void> delete(@PathVariable String id) {
        scope.requireSuperAdmin();
        if (repository.existsById(id)) {
            repository.deleteById(id);
        }
        return ApiResponse.ok(null, "Notificación eliminada");
    }

    @Data
    public static class BroadcastRequest {
        private String title;
        private String message;
        private String type;
        private String userId;
        private String plantId;
    }
}

