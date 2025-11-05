package com.example.springbootsample.service;

import com.example.springbootsample.exception.ResourceNotFoundException;
import com.example.springbootsample.model.Product;
import com.example.springbootsample.repository.ProductRepository;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.cache.annotation.CacheEvict;
import org.springframework.cache.annotation.CachePut;
import org.springframework.cache.annotation.Cacheable;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.scheduling.annotation.Async;
import org.springframework.stereotype.Service;

import java.time.LocalDateTime;
import java.util.List;

@Slf4j
@Service
@RequiredArgsConstructor
public class ProductService {

    private final ProductRepository productRepository;
    private final RabbitMQProducer rabbitMQProducer;

    @Cacheable(value = "products", key = "#id", unless = "#result == null")
    public Product getProductById(String id) {
        log.info("Fetching product from database: {}", id);
        return productRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("Product not found with id: " + id));
    }

    @Cacheable(value = "products")
    public List<Product> getAllProducts() {
        log.info("Fetching all products from database");
        return productRepository.findAll();
    }

    public Page<Product> getProducts(Pageable pageable) {
        return productRepository.findAll(pageable);
    }

    @CachePut(value = "products", key = "#product.id")
    public Product createProduct(Product product) {
        log.info("Creating new product: {}", product.getName());
        product.setCreatedAt(LocalDateTime.now());
        product.setUpdatedAt(LocalDateTime.now());
        Product savedProduct = productRepository.save(product);
        
        // Send message to RabbitMQ
        rabbitMQProducer.sendMessage("Product created: " + savedProduct.getName());
        
        return savedProduct;
    }

    @CachePut(value = "products", key = "#id")
    public Product updateProduct(String id, Product productDetails) {
        log.info("Updating product: {}", id);
        return productRepository.findById(id)
                .map(product -> {
                    product.setName(productDetails.getName());
                    product.setDescription(productDetails.getDescription());
                    product.setPrice(productDetails.getPrice());
                    product.setQuantity(productDetails.getQuantity());
                    product.setCategory(productDetails.getCategory());
                    product.setUpdatedAt(LocalDateTime.now());
                    return productRepository.save(product);
                })
                .orElseThrow(() -> new ResourceNotFoundException("Product not found with id: " + id));
    }

    @CacheEvict(value = "products", key = "#id")
    public void deleteProduct(String id) {
        log.info("Deleting product: {}", id);
        if (!productRepository.existsById(id)) {
            throw new ResourceNotFoundException("Product not found with id: " + id);
        }
        productRepository.deleteById(id);
        
        // Send message to RabbitMQ
        rabbitMQProducer.sendMessage("Product deleted with id: " + id);
    }

    @Async
    public void processProductAsync(Product product) {
        // Simulate long running task
        try {
            log.info("Processing product asynchronously: {}", product.getName());
            Thread.sleep(2000);
            log.info("Completed processing product: {}", product.getName());
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            log.error("Error processing product asynchronously", e);
        }
    }
}
