    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
batch:
    SET LR3 CR0 ; SET LR13 CR0 ;;
head:
    SET LR4 LR3 ; SET LR5 CR0 ; SET LR7 LR2 ;;
sample:
    SET LR6 LR4 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; ADDB LRD8 LR7 ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
{% for group in range((out0_d3 + 15) // 16) %}
{% for f in range([16, out0_d3 - group * 16] | min) %}
    MULT.VE LR0 {{ cr.coefficient }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; ADD LR6 LR6 {{ cr.blocks }} ;;
{% if group * 16 + f + 1 < out0_d3 %}
    ADDBI LRD10 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
{% endif %}
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR5 1 ; ADD LR7 LR7 {{ cr.in0_d0 }} ;;
    INC LR1 1 ;;
    BLT.S LR7 {{ cr.lane_limit }} no_wrap ;;
    SUB LR7 LR7 {{ cr.lane_limit }} ; INC LR4 1 ;;
no_wrap:
    BLT.S LR5 {{ cr.out0_d2 }} sample ;;
    ADD LR3 LR3 {{ cr.batch_gap }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.out0_d1 }} head ;;
    INC LR2 1 ;;
    BLT.S LR2 LR14 batch ;;
    HALT ;;
