package com.track60.controller;

import com.track60.dto.ApiResponse;
import com.track60.exception.ApiException;
import com.track60.model.MeetingRecordDocument;
import com.track60.repository.MeetingRecordRepository;
import com.track60.security.ScopeValidator;
import io.swagger.v3.oas.annotations.tags.Tag;
import lombok.Data;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.*;

import java.time.Instant;
import java.util.List;

@RestController
@RequestMapping("/api/v1/meeting-records")
@RequiredArgsConstructor
@Tag(name = "Actas y Registros de Reunión")
public class MeetingRecordController {

    private final MeetingRecordRepository repository;
    private final ScopeValidator scope;

    @GetMapping
    public ApiResponse<List<MeetingRecordDocument>> list(
            @RequestParam(required = false) String plantId,
            @RequestParam(required = false) String instanceId) {
        var current = scope.currentUser();
        if (instanceId != null && !instanceId.isBlank()) {
            return ApiResponse.ok(repository.findByInstanceId(instanceId.trim()).map(List::of).orElse(List.of()));
        }
        boolean isSuper = "superadmin".equalsIgnoreCase(current.getRol()) || "ultra_admin".equalsIgnoreCase(current.getRol());
        if (isSuper && (plantId == null || plantId.isBlank() || "ALL".equalsIgnoreCase(plantId))) {
            return ApiResponse.ok(repository.findAllByOrderByFechaRegistroDesc());
        }
        String resolvedPlant = isSuper ? plantId.trim() : current.getPlantId();
        return ApiResponse.ok(repository.findByPlantIdOrderByFechaRegistroDesc(resolvedPlant));
    }

    @PostMapping
    public ApiResponse<MeetingRecordDocument> save(@RequestBody SaveMeetingRequest req) {
        var current = scope.currentUser();
        if (req.getInstanceId() == null || req.getInstanceId().isBlank()
                || req.getTitulo() == null || req.getTitulo().isBlank()) {
            throw ApiException.badRequest("instanceId y titulo son obligatorios");
        }
        String instId = req.getInstanceId().trim();
        MeetingRecordDocument doc = repository.findByInstanceId(instId)
                .orElseGet(() -> MeetingRecordDocument.builder().instanceId(instId).build());

        doc.setActivityId(req.getActivityId());
        doc.setPlantId(req.getPlantId() != null && !req.getPlantId().isBlank() ? req.getPlantId() : current.getPlantId());
        doc.setUsuarioId(current.getUserId());
        doc.setUsuarioNombre(current.getNombre());
        doc.setTitulo(req.getTitulo().trim());
        doc.setFecha(req.getFecha());
        doc.setDescripcion(req.getDescripcion());
        doc.setParticipantes(req.getParticipantes());
        doc.setObservaciones(req.getObservaciones());
        doc.setCompromisos(req.getCompromisos());
        doc.setResponsablesCompromisos(req.getResponsablesCompromisos());
        doc.setFechaCumplimientoCompromisos(req.getFechaCumplimientoCompromisos());
        doc.setFotoOAdjuntoPath(req.getFotoOAdjuntoPath());
        doc.setFechaRegistro(Instant.now());

        return ApiResponse.ok(repository.save(doc), "Registro de reunión guardado");
    }

    @Data
    public static class SaveMeetingRequest {
        private String instanceId;
        private String activityId;
        private String plantId;
        private String titulo;
        private String fecha;
        private String descripcion;
        private String participantes;
        private String observaciones;
        private String compromisos;
        private String responsablesCompromisos;
        private String fechaCumplimientoCompromisos;
        private String fotoOAdjuntoPath;
    }
}
