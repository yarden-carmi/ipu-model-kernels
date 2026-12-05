{% if in0_d1 % 128 == 0 and in0_d2 % 128 == 0 %}
{% macro gather(advance) %}
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 {% if advance %}; ADDBI LRD2 1{% endif %}
{% endmacro %}

    // Visit a fixed d2 chunk across d1 before moving to the next chunk.
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR15 CR0 ; SET LR11 {{ cr.blocks }} ; SET LR1 CR0 ;;
    INC LR15 127 ;;
{% for i in range(7) %}
    ADD LR11 LR11 LR11 ;;
{% endfor %}
    SUB LR11 LR11 {{ cr.blocks }} ;;
    SUB LR11 LR11 {{ cr.blocks }} ;;
batch_aligned:
    SET LR9 LR8 ; SET LR13 CR1 ; SUB LR14 LR5 {{ cr.width }} ;;
chunk_aligned:
    SET LR10 LR9 ; SET LR5 LR14 ; SET LR7 CR1 ;;
block_aligned:
    SET LR6 CR0 ; SET LR3 CR0 ; SET LR12 LR10 ;;
    ADD LR4 LR10 LR11 ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
lane_aligned:
    {{ gather(false) }} ; ADD LR12 LR12 {{ cr.blocks }} ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
gather_aligned:
    {{ gather(true) }} ; ADD LR12 LR12 {{ cr.blocks }} ; LD.MULT R0 LR12 {{ cr.in0 }} ; BLT.S LR12 LR4 gather_aligned ;;
    {{ gather(true) }} ; SET LR12 LR10 ; ADD LR5 LR5 {{ cr.width }} ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    // AAQ sees the forwarded sum while the load primes the next gather.
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; LD.MULT R0 LR10 {{ cr.in0 }} ; SET LR3 CR0 ; INC LR6 1 ; BLT.S LR6 LR15 lane_aligned ;;
    INC LR10 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.blocks }} block_aligned ;;
    ADD LR9 LR9 LR11 ; INC LR14 1 ;;
    ADD LR9 LR9 {{ cr.blocks }} ;;
    ADD LR9 LR9 {{ cr.blocks }} ; INC LR13 1 ; BLT.S LR13 {{ cr.width }} chunk_aligned ;;
    INC LR5 1 ; ADD LR8 LR8 {{ cr.batch_stride }} ;;
    BLT.S LR5 {{ cr.rows }} batch_aligned ;;
    HALT ;;
{% else %}
{% macro add_store(ds) %}
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
row:
    // A fixed d1 lane across successive in0 rows becomes one output row.
    ADD LR12 LR8 LR9 ; SET LR10 {{ cr.in0_d2 }} ;;
chunk:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR11 CR0 ;;
    SET LR13 LR10 ;;
    BLE.S LR13 LR14 chunk_size ;;
    SET LR13 LR14 ;;
chunk_size:
    SUB LR10 LR10 LR13 ; DEC LR13 1 ;;
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; ADD LR12 LR12 {{ cr.blocks }} ; BEQ LR13 CR0 gathered ;;
    DEC LR13 1 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    BEQ LR13 CR0 gather_last ;;
    DEC LR13 1 ;;
gather:
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; LD.MULT R0 LR12 {{ cr.in0 }} ; ADD LR12 LR12 {{ cr.blocks }} ; ADDBI LRD2 1 ; INC LR11 1 ; BLT.S LR11 LR13 gather ;;
gather_last:
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; ADDBI LRD2 1 ; ADD LR12 LR12 {{ cr.blocks }} ;;
gathered:
    BEQ LR10 CR0 tail ;;
    {{ add_store('CR15') }}
    B chunk ;;
tail:
    {{ add_store(cr.tail) }}
    BEQ LR5 {{ cr.rows }} done ;;
    INC LR6 1 ; INC LR7 1 ;;
    BEQ LR7 {{ cr.in0_d1 }} batch ;;
    BLT.S LR6 LR14 row ;;
    SET LR6 CR0 ; INC LR9 1 ;;
    B row ;;
batch:
    ADD LR8 LR8 {{ cr.batch_stride }} ; SET LR9 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
    B row ;;
done:
    HALT ;;
{% endif %}
