{% set cb = (in0_d1 + 127) // 128 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% macro gather_one(j) %}
    LD.MULT R0 LR4 {{ cr.in0 }} {% if j %}; ADDBI LRD2 1 {% endif %};;
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR4 {{ out0_d0 * cb }} ;;
{% endmacro %}
    SET LR9 CR0 ; SET LR12 CR0 ; SET LR7 CR0 ;;
phase:
    SET LR6 CR0 ; SET LR8 CR0 ; SET LR10 LR9 ;;
channel:
    SET LR11 LR10 ; SET LR13 CR0 ;;
chunk:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    SET LR4 LR11 ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {% if out0_d1 <= 32 %}
    {% for j in range(out0_d1) %}{{ gather_one(j) }}{% endfor %}
    BEQ LR0 CR0 last_chunk ;;
    {% else %}
gather:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR4 {{ out0_d0 * cb }} ; INC LR5 1 ; INC LR13 1 ;;
    ADDBI LRD2 1 ; BEQ LR13 {{ cr.out0_d1 }} last_chunk ;;
    BLT.S LR5 {{ cr.limit128 }} gather ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; SET LR11 LR4 ;;
    INC LR7 1 ; BEQ LR0 CR0 chunk ;;
    {% endif %}
last_chunk:
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR6 1 ; INC LR8 1 ;;
    INC LR7 1 ;;
    {% if in0_d1 > 128 %}
    BNE LR6 {{ cr.limit128 }} no_block ;;
    SET LR6 CR0 ; INC LR10 1 ;;
no_block:
    {% endif %}
    BLT.S LR8 {{ cr.out0_d2 }} channel ;;
    INC LR9 {{ cb }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.out0_d0 }} phase ;;
    HALT ;;
