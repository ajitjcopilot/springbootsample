package com.example.springbootsample.aop;

import io.micrometer.observation.Observation;
import io.micrometer.observation.ObservationRegistry;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.aspectj.lang.ProceedingJoinPoint;
import org.aspectj.lang.annotation.Around;
import org.aspectj.lang.annotation.Aspect;
import org.aspectj.lang.reflect.MethodSignature;
import org.springframework.stereotype.Component;

@Aspect
@Component
@Slf4j
@RequiredArgsConstructor
public class MonitoringAspect {

    private final ObservationRegistry observationRegistry;

    @Around("execution(* com.example.springbootsample.service.*.*(..))")
    public Object measureMethodExecutionTime(ProceedingJoinPoint joinPoint) throws Throwable {
        MethodSignature signature = (MethodSignature) joinPoint.getSignature();
        String className = joinPoint.getTarget().getClass().getSimpleName();
        String methodName = signature.getName();
        
        return Observation.createNotObserved(
            Observation.createNotStarted("service.method.execution", observationRegistry)
                .contextualName(className + "." + methodName)
                .lowCardinalityKeyValue("class", className)
                .lowCardinalityKeyValue("method", methodName)
                .observe(() -> {
                    try {
                        log.debug("Executing {}#{}", className, methodName);
                        return joinPoint.proceed();
                    } catch (Throwable e) {
                        log.error("Error in {}#{}", className, methodName, e);
                        throw new RuntimeException(e);
                    }
                })
        );
    }
}
