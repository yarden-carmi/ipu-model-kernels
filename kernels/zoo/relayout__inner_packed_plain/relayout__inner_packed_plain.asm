{% if in0_d3 == 64 and in0_d2 % 32 == 0 %}
{# Each source row contains two complete output rows; reuse the load. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
fast:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    SET LR4 {{ cr.idx_lo }} ; SET LR5 {{ cr.idx_hi }} ; SET LR6 {{ cr.idx_lo }} ;;
    SET LR7 {{ cr.idx_hi }} ;;
    {% for i in range(8) %}
    {% if i %}ADDBI LRD4 8 ; ADDBI LRD6 8 ;;{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0{% if i == 7 %} ; ACTIVATE.QUANTIZE identity {{ cr.width_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% endif %} ;;
    {% endfor %}
    INC LR2 1 ; ADDBI LRD4 8 ; SET LR6 {{ cr.idx_lo }} ;;
    SET LR7 {{ cr.idx_hi }} ;;
    {% for i in range(8) %}
    {% if i %}ADDBI LRD4 8 ; ADDBI LRD6 8 ;;{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0{% if i == 7 %} ; ACTIVATE.QUANTIZE identity {{ cr.width_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% endif %} ;;
    {% endfor %}
    INC LR1 1 ; INC LR2 1 ;;
    BLT.S LR1 {{ cr.fast_rows }} fast ;;
    HALT ;;
{% else %}
{# Walk each packed group in linear order and scatter its elements to padded rows. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
plane:
    SET LR12 CR0 ;;
group:
    SET LR13 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR14 LR1 ; SET LR15 CR0 ;;
row:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
element:
    LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; INC LR15 1 ;;
    ADDBI LRD4 1 ; ADDBI LRD6 1 ; INC LR8 1 ; BLT.S LR15 {{ cr.lanes }} source_ok ;;
    INC LR14 1 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR15 CR0 ;;
source_ok:
    BLT.S LR8 {{ cr.lanes }} output_ok ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    INC LR2 1 ;;
output_ok:
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.width }} element ;;
    {% if in0_d3 % 128 %}
    ACTIVATE.QUANTIZE identity {{ cr.width_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    {% endif %}
    SET LR3 CR0 ; INC LR12 1 ; INC LR13 1 ;;
    BLT.S LR12 {{ cr.height }} more_height ;;
    ADD LR1 LR1 {{ cr.packed_group_rows }} ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.plane_total }} plane ;;
    HALT ;;
more_height:
    {% set unused = 0 %}
    SET LR9 CR0 ;;
    INC LR9 32 ;;
    BLT.S LR13 LR9 row ;;
    ADD LR1 LR1 {{ cr.packed_group_rows }} ; BEQ CR0 CR0 group ;;
{% endif %}
