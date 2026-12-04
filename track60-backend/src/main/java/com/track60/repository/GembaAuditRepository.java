package com.track60.repository;

import com.track60.model.GembaAuditDocument;
import org.springframework.data.mongodb.repository.MongoRepository;

import java.util.List;

public interface GembaAuditRepository extends MongoRepository<GembaAuditDocument, String> {
    List<GembaAuditDocument> findAllByOrderByCreatedAtDesc();
    List<GembaAuditDocument> findByPlantIdOrderByCreatedAtDesc(String plantId);
}
