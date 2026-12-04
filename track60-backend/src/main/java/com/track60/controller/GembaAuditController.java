package com.track60.controller;

import com.track60.dto.ApiResponse;
import com.track60.exception.ApiException;
import com.track60.model.GembaAuditDocument;
import com.track60.repository.GembaAuditRepository;
import com.track60.security.ScopeValidator;
import io.swagger.v3.oas.annotations.tags.Tag;
import lombok.Data;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.*;

import java.time.Instant;
import java.time.LocalDate;
import java.util.List;

@RestController
@RequestMapping("/api/v1/gemba-audits")
@RequiredArgsConstructor
@Tag(name = "Auditorias 5S Gemba")
public class GembaAuditController {

    private final GembaAuditRepository repository;
    private final ScopeValidator scope;

    @GetMapping
    public ApiResponse<List<GembaAuditDocument>> list(@RequestParam(required = false) String plantId) {
        var current = scope.currentUser();
        boolean isSuper = "superadmin".equalsIgnoreCase(current.getRol()) || "ultra_admin".equalsIgnoreCase(current.getRol());
        if (isSuper) {
            if (plantId != null && !plantId.isBlank() && !"ALL".equalsIgnoreCase(plantId)) {
                return ApiResponse.ok(repository.findByPlantIdOrderByCreatedAtDesc(plantId));
            }
            return ApiResponse.ok(repository.findAllByOrderByCreatedAtDesc());
        }
        String effectivePlant = current.getPlantId() != null && !current.getPlantId().isBlank() ? current.getPlantId() : "PL-EXTRUSA";
        return ApiResponse.ok(repository.findByPlantIdOrderByCreatedAtDesc(effectivePlant));
    }

    @PostMapping
    public ApiResponse<GembaAuditDocument> create(@RequestBody CreateGembaAuditRequest req) {
        var current = scope.currentUser();
        String rol = current.getRol() != null ? current.getRol().toLowerCase() : "";
        boolean isAllowed = rol.equals("supervisor") || rol.equals("admin") || rol.equals("plant_admin")
                || rol.equals("superadmin") || rol.equals("ultra_admin");
        if (!isAllowed) {
            throw ApiException.forbidden("No tienes permisos para registrar auditorías 5S.");
        }

        boolean isSuper = rol.equals("superadmin") || rol.equals("ultra_admin");
        String targetPlant = (isSuper && req.getPlantId() != null && !req.getPlantId().isBlank() && !"ALL".equalsIgnoreCase(req.getPlantId()))
                ? req.getPlantId().trim()
                : (current.getPlantId() != null && !current.getPlantId().isBlank() ? current.getPlantId() : "PL-EXTRUSA");

        int s1 = clampScore(req.getSeiri());
        int s2 = clampScore(req.getSeiton());
        int s3 = clampScore(req.getSeiso());
        int s4 = clampScore(req.getSeiketsu());
        int s5 = clampScore(req.getShitsuke());
        int calcScore = (int) Math.round(((s1 + s2 + s3 + s4 + s5) / 5.0) * 20.0);

        GembaAuditDocument doc = GembaAuditDocument.builder()
                .plantId(targetPlant)
                .area(req.getArea() != null && !req.getArea().isBlank() ? req.getArea().trim() : "Piso de Producción")
                .supervisorId(current.getUserId())
                .supervisorNombre(current.getNombre())
                .score(req.getScore() != null ? req.getScore() : calcScore)
                .seiri(s1)
                .seiton(s2)
                .seiso(s3)
                .seiketsu(s4)
                .shitsuke(s5)
                .hallazgos(req.getHallazgos() != null ? req.getHallazgos().trim() : "")
                .fecha(req.getFecha() != null && !req.getFecha().isBlank() ? req.getFecha().trim() : LocalDate.now().toString())
                .createdAt(Instant.now())
                .build();

        return ApiResponse.ok(repository.save(doc), "Auditoría 5S registrada");
    }

    private int clampScore(Integer val) {
        if (val == null) return 5;
        return Math.max(1, Math.min(5, val));
    }

    @Data
    public static class CreateGembaAuditRequest {
        private String plantId;
        private String area;
        private Integer score;
        private Integer seiri;
        private Integer seiton;
        private Integer seiso;
        private Integer seiketsu;
        private Integer shitsuke;
        private String hallazgos;
        private String fecha;
    }
}
