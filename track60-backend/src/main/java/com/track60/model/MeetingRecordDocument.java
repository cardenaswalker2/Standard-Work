package com.track60.model;

import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;
import org.springframework.data.annotation.Id;
import org.springframework.data.mongodb.core.index.Indexed;
import org.springframework.data.mongodb.core.mapping.Document;

import java.time.Instant;

@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
@Document(collection = "meeting_records")
public class MeetingRecordDocument {
    @Id
    private String id;

    @Indexed
    private String instanceId;
    private String activityId;
    private String plantId;
    private String usuarioId;
    private String usuarioNombre;

    private String titulo;
    private String fecha;
    private String descripcion;
    private String participantes;
    private String observaciones;
    private String compromisos;
    private String responsablesCompromisos;
    private String fechaCumplimientoCompromisos;
    private String fotoOAdjuntoPath;

    private Instant fechaRegistro;
}
