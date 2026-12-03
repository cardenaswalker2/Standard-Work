package com.track60.model;

import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;
import org.springframework.data.annotation.Id;
import org.springframework.data.mongodb.core.index.CompoundIndex;
import org.springframework.data.mongodb.core.mapping.Document;

import java.time.Instant;

@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
@Document(collection = "subtask_executions")
@CompoundIndex(name = "idx_subexec_inst_sub", def = "{'instanceId': 1, 'subtaskId': 1}")
public class SubtaskExecutionDocument {
    @Id
    private String id;

    private String subtaskId;
    private String instanceId;
    private String activityId;
    private String plantId;
    private String userId;

    @Builder.Default
    private boolean reportada = true;

    @Builder.Default
    private boolean completada = true;

    @Builder.Default
    private String estadoValidacion = "Reportada";

    @Builder.Default
    private boolean aprobada = false;

    @Builder.Default
    private boolean rechazada = false;

    private String motivoRechazo;
    private String revisorId;
    private String supervisorId;
    private String comentarioSupervisor;
    private String fotoPath;
    private String comentario;
    private Double valorMedido;

    private Instant fechaReporte;
    private Instant fechaRevision;
    private Instant fechaValidacion;
}
