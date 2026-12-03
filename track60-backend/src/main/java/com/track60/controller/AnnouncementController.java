package com.track60.controller;

import com.track60.dto.ApiResponse;
import com.track60.exception.ApiException;
import com.track60.model.AnnouncementDocument;
import com.track60.repository.AnnouncementRepository;
import com.track60.security.ScopeValidator;
import io.swagger.v3.oas.annotations.tags.Tag;
import lombok.Data;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/v1/announcements")
@RequiredArgsConstructor
@Tag(name = "Anuncios")
public class AnnouncementController {

    private final AnnouncementRepository repository;
    private final ScopeValidator scope;

    @GetMapping
    public ApiResponse<List<AnnouncementDocument>> list() {
        var current = scope.currentUser();
        if ("superadmin".equalsIgnoreCase(current.getRol()) || "ultra_admin".equalsIgnoreCase(current.getRol())) {
            return ApiResponse.ok(repository.findAllByOrderByCreatedAtDesc());
        }
        String plantId = current.getPlantId() != null && !current.getPlantId().isBlank() ? current.getPlantId() : "ALL";
        return ApiResponse.ok(repository.findByPlantIdInOrderByCreatedAtDesc(List.of("ALL", plantId)));
    }

    @PostMapping
    public ApiResponse<AnnouncementDocument> create(@RequestBody CreateAnnouncementRequest req) {
        scope.requireAdminOrSuperAdmin();
        var current = scope.currentUser();
        boolean isSuper = "superadmin".equalsIgnoreCase(current.getRol()) || "ultra_admin".equalsIgnoreCase(current.getRol());
        String targetPlant = (req.getPlantId() != null && !req.getPlantId().isBlank()) ? req.getPlantId().trim() : "ALL";
        if (!isSuper) {
            targetPlant = current.getPlantId();
        }
        if (req.getTitulo() == null || req.getTitulo().isBlank()) {
            throw ApiException.badRequest("El título del anuncio es obligatorio");
        }
        AnnouncementDocument doc = AnnouncementDocument.builder()
                .plantId(targetPlant)
                .tipo(req.getTipo() != null && !req.getTipo().isBlank() ? req.getTipo().trim() : "Otro")
                .titulo(req.getTitulo().trim())
                .mensaje(req.getMensaje() != null ? req.getMensaje().trim() : "")
                .dias(req.getDias() != null && !req.getDias().isBlank() ? req.getDias().trim() : "1,2,3,4,5")
                .creadoPor(current.getNombre())
                .creadoPorRol(current.getRol())
                .build();
        return ApiResponse.ok(repository.save(doc), "Anuncio publicado");
    }

    @PutMapping("/{id}")
    public ApiResponse<AnnouncementDocument> update(
            @PathVariable String id,
            @RequestBody CreateAnnouncementRequest req) {
        scope.requireAdminOrSuperAdmin();
        var current = scope.currentUser();
        boolean isSuper = "superadmin".equalsIgnoreCase(current.getRol()) || "ultra_admin".equalsIgnoreCase(current.getRol());
        AnnouncementDocument doc = repository.findById(id)
                .orElseThrow(() -> ApiException.notFound("Anuncio no encontrado"));
        if (!isSuper && !doc.getPlantId().equals(current.getPlantId())) {
            throw ApiException.forbidden("Solo puedes editar anuncios de tu propia planta");
        }
        if (req.getTitulo() == null || req.getTitulo().isBlank()) {
            throw ApiException.badRequest("El título del anuncio es obligatorio");
        }
        if (isSuper && req.getPlantId() != null && !req.getPlantId().isBlank()) {
            doc.setPlantId(req.getPlantId().trim());
        }
        if (req.getTipo() != null && !req.getTipo().isBlank()) {
            doc.setTipo(req.getTipo().trim());
        }
        doc.setTitulo(req.getTitulo().trim());
        doc.setMensaje(req.getMensaje() != null ? req.getMensaje().trim() : "");
        if (req.getDias() != null && !req.getDias().isBlank()) {
            doc.setDias(req.getDias().trim());
        }
        return ApiResponse.ok(repository.save(doc), "Anuncio actualizado");
    }

    @DeleteMapping("/{id}")
    public ApiResponse<Void> delete(@PathVariable String id) {
        scope.requireAdminOrSuperAdmin();
        var current = scope.currentUser();
        boolean isSuper = "superadmin".equalsIgnoreCase(current.getRol()) || "ultra_admin".equalsIgnoreCase(current.getRol());
        AnnouncementDocument doc = repository.findById(id)
                .orElseThrow(() -> ApiException.notFound("Anuncio no encontrado"));
        if (!isSuper && !doc.getPlantId().equals(current.getPlantId())) {
            throw ApiException.forbidden("Solo puedes eliminar anuncios de tu propia planta");
        }
        repository.deleteById(id);
        return ApiResponse.ok(null, "Anuncio eliminado");
    }

    @Data
    public static class CreateAnnouncementRequest {
        private String plantId;
        private String tipo;
        private String titulo;
        private String mensaje;
        private String dias;
    }
}
