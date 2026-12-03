package com.track60.controller;

import com.track60.dto.ApiResponse;
import com.track60.exception.ApiException;
import com.track60.model.SubtaskExecutionDocument;
import com.track60.repository.ActivityInstanceRepository;
import com.track60.repository.SubtaskExecutionRepository;
import com.track60.security.ScopeValidator;
import io.swagger.v3.oas.annotations.tags.Tag;
import lombok.Data;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.*;

import java.time.Instant;
import java.util.List;

@RestController
@RequestMapping("/api/v1/subtask-executions")
@RequiredArgsConstructor
@Tag(name = "Ejecución de Subtareas")
public class SubtaskExecutionController {

    private final SubtaskExecutionRepository repository;
    private final ActivityInstanceRepository instanceRepository;
    private final ScopeValidator scope;

    @GetMapping
    public ApiResponse<List<SubtaskExecutionDocument>> list(
            @RequestParam(required = false) String plantId,
            @RequestParam(required = false) String instanceId) {
        var current = scope.currentUser();
        if (instanceId != null && !instanceId.isBlank()) {
            return ApiResponse.ok(repository.findByInstanceId(instanceId.trim()));
        }
        boolean isSuper = "superadmin".equalsIgnoreCase(current.getRol()) || "ultra_admin".equalsIgnoreCase(current.getRol());
        if (isSuper && (plantId == null || plantId.isBlank() || "ALL".equalsIgnoreCase(plantId))) {
            return ApiResponse.ok(repository.findAllByOrderByFechaReporteDesc());
        }
        String resolvedPlant = isSuper ? plantId.trim() : current.getPlantId();
        return ApiResponse.ok(repository.findByPlantIdOrderByFechaReporteDesc(resolvedPlant));
    }

    @PostMapping
    public ApiResponse<SubtaskExecutionDocument> report(@RequestBody ReportRequest req) {
        var current = scope.currentUser();
        if (req.getInstanceId() == null || req.getInstanceId().isBlank()
                || req.getSubtaskId() == null || req.getSubtaskId().isBlank()) {
            throw ApiException.badRequest("instanceId y subtaskId son obligatorios");
        }
        String instId = req.getInstanceId().trim();
        String subId = req.getSubtaskId().trim();

        SubtaskExecutionDocument doc = repository.findByInstanceIdAndSubtaskId(instId, subId)
                .orElseGet(() -> SubtaskExecutionDocument.builder()
                        .instanceId(instId)
                        .subtaskId(subId)
                        .build());

        doc.setActivityId(req.getActivityId());
        doc.setPlantId(req.getPlantId() != null && !req.getPlantId().isBlank() ? req.getPlantId() : current.getPlantId());
        doc.setUserId(current.getUserId());
        doc.setReportada(true);
        doc.setCompletada(true);
        doc.setEstadoValidacion("Reportada");
        doc.setAprobada(false);
        doc.setRechazada(false);
        doc.setMotivoRechazo(null);
        doc.setFotoPath(req.getFotoPath());
        doc.setComentario(req.getComentario());
        doc.setValorMedido(req.getValorMedido());
        doc.setFechaReporte(Instant.now());

        SubtaskExecutionDocument saved = repository.save(doc);

        instanceRepository.findById(instId).ifPresent(inst -> {
            List<SubtaskExecutionDocument> all = repository.findByInstanceId(instId);
            int reportedCount = (int) all.stream().filter(SubtaskExecutionDocument::isReportada).count();
            inst.setSubtasksReported(reportedCount);
            if (inst.getSubtasksTotal() > 0 && reportedCount >= inst.getSubtasksTotal()) {
                inst.setDone(true);
                inst.setState("Reportada");
            }
            instanceRepository.save(inst);
        });

        return ApiResponse.ok(saved, "Subtarea reportada");
    }

    @PatchMapping("/{id}/review")
    public ApiResponse<SubtaskExecutionDocument> review(
            @PathVariable String id,
            @RequestBody ReviewRequest req) {
        var current = scope.currentUser();
        if ("operador".equalsIgnoreCase(current.getRol())) {
            throw ApiException.forbidden("Solo supervisores o administradores pueden revisar subtareas");
        }
        SubtaskExecutionDocument doc = repository.findById(id)
                .orElseThrow(() -> ApiException.notFound("Ejecución de subtarea no encontrada"));

        doc.setAprobada(req.isAprobada());
        doc.setRechazada(!req.isAprobada());
        doc.setEstadoValidacion(req.isAprobada() ? "Aprobada" : "Rechazada");
        doc.setMotivoRechazo(req.isAprobada() ? null : req.getMotivoRechazo());
        doc.setRevisorId(current.getUserId());
        doc.setSupervisorId(current.getUserId());
        doc.setComentarioSupervisor(req.getMotivoRechazo());
        doc.setFechaRevision(Instant.now());
        doc.setFechaValidacion(Instant.now());

        SubtaskExecutionDocument saved = repository.save(doc);

        if (doc.getInstanceId() != null) {
            instanceRepository.findById(doc.getInstanceId()).ifPresent(inst -> {
                List<SubtaskExecutionDocument> all = repository.findByInstanceId(doc.getInstanceId());
                int approvedCount = (int) all.stream().filter(SubtaskExecutionDocument::isAprobada).count();
                inst.setSubtasksApproved(approvedCount);
                if (req.isAprobada() && inst.getSubtasksTotal() > 0 && approvedCount >= inst.getSubtasksTotal()) {
                    inst.setDone(true);
                    inst.setState("Validada");
                }
                instanceRepository.save(inst);
            });
        }

        return ApiResponse.ok(saved, req.isAprobada() ? "Evidencia aprobada" : "Evidencia rechazada");
    }

    @DeleteMapping("/{id}")
    public ApiResponse<Void> delete(@PathVariable String id) {
        var current = scope.currentUser();
        if ("operador".equalsIgnoreCase(current.getRol())) {
            throw ApiException.forbidden("Solo supervisores o administradores pueden eliminar evidencias");
        }
        SubtaskExecutionDocument doc = repository.findById(id)
                .orElseThrow(() -> ApiException.notFound("Ejecución de subtarea no encontrada"));
        String instId = doc.getInstanceId();
        repository.deleteById(id);

        if (instId != null) {
            instanceRepository.findById(instId).ifPresent(inst -> {
                List<SubtaskExecutionDocument> all = repository.findByInstanceId(instId);
                int reportedCount = (int) all.stream().filter(SubtaskExecutionDocument::isReportada).count();
                int approvedCount = (int) all.stream().filter(SubtaskExecutionDocument::isAprobada).count();
                inst.setSubtasksReported(reportedCount);
                inst.setSubtasksApproved(approvedCount);
                if (inst.getSubtasksTotal() > 0 && reportedCount < inst.getSubtasksTotal() && !"Validada".equalsIgnoreCase(inst.getState())) {
                    inst.setDone(false);
                    inst.setState("Pendiente");
                }
                instanceRepository.save(inst);
            });
        }
        return ApiResponse.ok(null, "Evidencia eliminada");
    }

    @Data
    public static class ReportRequest {
        private String subtaskId;
        private String instanceId;
        private String activityId;
        private String plantId;
        private String fotoPath;
        private String comentario;
        private Double valorMedido;
    }

    @Data
    public static class ReviewRequest {
        private boolean aprobada;
        private String motivoRechazo;
    }
}
