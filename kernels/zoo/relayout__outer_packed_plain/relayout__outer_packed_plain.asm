{# Gather each pair of packed pixels into the output row. #}
{% macro chunk(n, mask, tag) %}
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR12 CR0 ;;
{% if n // 2 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if n // 2 > 1 %}
    DEC LR12 {{ n // 2 - 2 }} ;;
{{ tag }}_pair:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD8 7 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; ADD LR1 LR1 {{ cr.stride }} ; ADD LR2 LR2 {{ cr.stride }} ; ADDBI LRD8 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    ADDBI LRD8 1 ; INC LR12 1 ; BLT.S LR12 CR0 {{ tag }}_pair ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD8 7 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; ADD LR1 LR1 {{ cr.stride }} ; ADD LR2 LR2 {{ cr.stride }} ; ADDBI LRD8 1 ;;
{% if n % 2 %}
    ADDBI LRD8 1 ;;
{% endif %}
{% endif %}
{% if n % 2 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD8 7 ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR14 CR0 ;;
    DEC LR3 1 ;;
    SET LR15 CR0 ;;
batch:
    SET LR10 LR15 ; ADD LR11 LR15 {{ cr.odd_row }} ; SET LR13 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
    ADDB LRD6 {{ cr.odd_lane }} ;;
height:
    SET LR1 LR10 ; SET LR2 LR11 ;;
{% if in0_d2 // 128 %}
{% if in0_d2 // 128 > 32 %}
    SET LR12 CR0 ;;
large_chunk:
    SET LR8 CR0 ; SET LR9 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
large_pair:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD8 7 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; ADD LR1 LR1 {{ cr.stride }} ; ADD LR2 LR2 {{ cr.stride }} ; ADDBI LRD8 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    ADDBI LRD8 1 ; BLT.S LR9 {{ cr.pair_stop }} large_pair ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD8 7 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; ADD LR1 LR1 {{ cr.stride }} ; ADD LR2 LR2 {{ cr.stride }} ; ADDBI LRD8 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR12 1 ; BLT.S LR12 {{ cr.chunk_last }} large_chunk ;;
{% else %}
{% for c in range(in0_d2 // 128) %}
    {{ chunk(128, cr.active, 'full_' ~ c) }}
{% endfor %}
{% endif %}
{% endif %}
{% if in0_d2 % 128 %}
    {{ chunk(in0_d2 % 128, cr.tail, 'tail') }}
{% endif %}
    ADDBI LRD4 1 ; ADDBI LRD6 1 ; INC LR13 1 ;;
    BNE LR5 {{ cr.wrap }} even_ok ;;
    SET LR4 CR0 ; SET LR5 CR0 ; INC LR10 1 ;;
even_ok:
    BNE LR7 {{ cr.wrap }} odd_ok ;;
    SET LR6 CR0 ; SET LR7 CR0 ; INC LR11 1 ;;
odd_ok:
    BLT.S LR13 {{ cr.dimensions }}.L height ;;
    ADD LR15 LR15 {{ cr.batch_stride }} ; INC LR14 1 ; BLT.S LR14 {{ cr.dimensions }}.H batch ;;
    HALT ;;
