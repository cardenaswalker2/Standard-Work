package com.track60.repository;

import com.track60.model.SubtaskExecutionDocument;
import org.springframework.data.mongodb.repository.MongoRepository;

import java.util.List;
import java.util.Optional;

public interface SubtaskExecutionRepository extends MongoRepository<SubtaskExecutionDocument, String> {
    List<SubtaskExecutionDocument> findByInstanceId(String instanceId);
    Optional<SubtaskExecutionDocument> findByInstanceIdAndSubtaskId(String instanceId, String subtaskId);
    List<SubtaskExecutionDocument> findByPlantIdOrderByFechaReporteDesc(String plantId);
    List<SubtaskExecutionDocument> findByPlantIdAndEstadoValidacion(String plantId, String estadoValidacion);
    List<SubtaskExecutionDocument> findAllByOrderByFechaReporteDesc();
}
