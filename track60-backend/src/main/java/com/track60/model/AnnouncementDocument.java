package com.track60.model;

import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;
import org.springframework.data.annotation.CreatedDate;
import org.springframework.data.annotation.Id;
import org.springframework.data.mongodb.core.mapping.Document;

import java.time.Instant;

@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
@Document(collection = "anuncios")
public class AnnouncementDocument {
    @Id
    private String id;

    private String plantId; // "ALL" o ID de planta específica
    private String tipo; // Visita, Auditoria, Parada, Otro
    private String titulo;
    private String mensaje;
    private String dias; // Ej: "1,2,3,4,5"
    private String creadoPor;
    private String creadoPorRol;

    @CreatedDate
    private Instant createdAt;
}
