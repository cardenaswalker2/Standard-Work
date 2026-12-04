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
@Document(collection = "gemba_audits")
public class GembaAuditDocument {
    @Id
    private String id;

    private String plantId;
    private String area;
    private String supervisorId;
    private String supervisorNombre;
    private Integer score; // 0-100%
    private Integer seiri; // 1-5
    private Integer seiton; // 1-5
    private Integer seiso; // 1-5
    private Integer seiketsu; // 1-5
    private Integer shitsuke; // 1-5
    private String hallazgos;
    private String fecha; // YYYY-MM-DD

    @CreatedDate
    private Instant createdAt;
}
