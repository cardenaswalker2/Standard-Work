package com.track60.repository;

import com.track60.model.AnnouncementDocument;
import org.springframework.data.mongodb.repository.MongoRepository;

import java.util.List;

public interface AnnouncementRepository extends MongoRepository<AnnouncementDocument, String> {
    List<AnnouncementDocument> findByPlantIdInOrderByCreatedAtDesc(List<String> plantIds);
    List<AnnouncementDocument> findAllByOrderByCreatedAtDesc();
}
