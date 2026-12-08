{% set step = 16 if in0_d1 % 16 == 0 else (8 if in0_d1 % 8 == 0 else 1) %}
{% set tail_lanes = (out0_d1 * out0_d2 - 1) % 128 + 1 %}
{% set lo = cr.map_lo if step > 1 else 'CR0' %}
{% set hi = cr.map_hi if step > 1 else 'CR0' %}
{% set map_step = 8 if step > 1 else 1 %}
{% macro gather_slice(shift) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 {{ 0 if step > 1 else 7 }} {% if shift %}; ADDBI LRD6 {{ shift }} ; ADDBI LRD8 {{ shift }}{% endif %} ;;
{% endmacro %}
{% macro store(ds) %}
    MULT.VE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
batch:
    SET LR2 LR3 ; ADD LR12 LR1 {{ cr.penultimate }} ; ADD LR13 LR1 {{ cr.batch_rows }} ;;
    SET LR11 {{ cr.channels }} ;;
    # The view selects spatial positions p * out0_d0 + batch.
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR5 CR0 ; SET LR6 {{ lo }} ; SET LR7 {{ hi }} ;;
    SET LR10 CR0 ; SET LR8 {{ lo }} ; SET LR9 {{ hi }} ;;
gather:
{% for part in range(2 if step == 16 else 1) %}
    {{ gather_slice(8 if part else 0) }}
{% endfor %}
    INC LR5 {{ step }} ; INC LR10 {{ step }} ; DEC LR11 {{ step }} ;;
{% if tail_lanes != 128 %}
    BNE LR1 LR12 not_tail ;;
    BEQ LR10 LR4 flush_tail ;;
not_tail:
{% endif %}
    BEQ LR10 LR14 flush ;;
    ADDBI LRD8 {{ map_step }} ;;
advance:
    BEQ LR11 CR0 next_pixel ;;
    BEQ LR5 LR14 next_chunk ;;
    ADDBI LRD6 {{ map_step }} ; BEQ CR0 CR0 gather ;;
next_pixel:
    ADD LR2 LR2 LR15 ; SET LR11 {{ cr.channels }} ; BEQ CR0 CR0 reload ;;
next_chunk:
    INC LR2 1 ;;
reload:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR5 CR0 ; SET LR6 {{ lo }} ; SET LR7 {{ hi }} ; BEQ CR0 CR0 gather ;;
flush:
    LD.MULT R1 LR1 {{ cr.in1 }} ;;
    {{ store(cr.full) }}
    BEQ LR1 LR12 live_done ;;
    INC LR1 1 ; SET LR10 CR0 ; SET LR8 {{ lo }} ;;
    SET LR9 {{ hi }} ; BEQ CR0 CR0 advance ;;
{% if tail_lanes != 128 %}
flush_tail:
    LD.MULT R1 LR1 {{ cr.in1 }} ;;
    {{ store(cr.tail) }}
{% endif %}
live_done:
    INC LR1 1 ;;
    BEQ LR1 LR13 batch_done ;;
pad:
    SET LR5 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    BLT.S LR1 LR13 pad ;;
batch_done:
    INC LR3 {{ (in0_d1 + 127) // 128 }} ; BLT.S LR13 {{ cr.batch_end }} batch ;;
    HALT ;;
