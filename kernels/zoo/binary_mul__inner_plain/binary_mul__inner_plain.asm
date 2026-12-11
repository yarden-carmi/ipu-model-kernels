{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR3 CR0 ;;
{% if in0_d3 != 32 %}
    DEC LR5 1 ;;
    LD.LUT 0 CR0 LR5 ; INC LR5 1 ;;
    LD.LUT 1 CR0 LR5 ; INC LR5 1 ;;
    LD.LUT 2 CR0 LR5 ; INC LR5 1 ;;
    LD.LUT 3 CR0 LR5 ; INC LR5 1 ;;
    LD.LUT 4 CR0 LR5 ; INC LR5 1 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.scalar }} LR14 ;;
{% endif %}
plane:
    SET LR2 CR0 ; SET LR10 LR1 ; SET LR11 CR0 ;;
row:
    SET LR4 LR10 ; SET LR7 CR0 ;;
tile:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR6 CR0 ;;
    INC LR7 1 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ;;
    INC LR5 128 ; ADDB LRD8 LR11 ; BNE LR7 {{ cr.oc }} gather ;;
    SET LR5 LR15 ;;
gather:
{% if in0_d3 == 32 %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR14 ;;
{% else %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
{% endif %}
gather_next:
{% if in0_d3 == 32 and in0_d2 <= 32 %}
    {% for i in range(in0_d2) %}
    MULT.RC.VE LR14 CR1 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD8 LRD12 7{% if i > 0 %} ; ADDBI LRD12 1{% endif %}{% if i + 1 < in0_d2 %} ; ADD LR4 LR4 {{ cr.ic }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR14{% endif %} ;;
    {% endfor %}
    B gathered ;;
{% else %}
{% if in0_d3 == 32 %}
    MULT.RC.VE LR14 CR1 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD8 LRD12 7 ; ADD LR4 LR4 {{ cr.ic }} ; INC LR6 1 ;;
{% else %}
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7 ; ADD LR4 LR4 {{ cr.ic }} ; INC LR6 1 ;;
{% endif %}
    BEQ LR6 LR5 gathered ;;
{% if in0_d3 == 32 %}
    ADDBI LRD12 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR14 ; B gather_next ;;
{% else %}
    ADDBI LRD12 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; B gather_next ;;
{% endif %}
{% endif %}
gathered:
    BNE LR7 {{ cr.oc }} full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; B stored ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
stored:
    INC LR3 1 ; BLT.S LR7 {{ cr.oc }} tile ;;
    INC LR2 1 ; INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 same_chunk ;;
    INC LR10 1 ;;
same_chunk:
    BLT.S LR2 {{ cr.h }} row ;;
    ADD LR1 LR1 {{ cr.plane_rows }} ; INC LR0 1 ;;
    BLT.S LR0 {{ cr.planes }} plane ;;
    HALT ;;
