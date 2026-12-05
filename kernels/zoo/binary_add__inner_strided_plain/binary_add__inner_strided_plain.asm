    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
outer:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 LR2 ;;
row:
    SET LR10 LR4 ; SET LR11 LR5 ; SET LR15 CR0 ;;
block:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR14 CR0 ;;
element:
    SET LR12 LR10 ; SET LR13 LR11 ;;
{% if in0_d2 <= 4096 %}
{% for _ in range((in0_d2 - 1) // 128) %}
    BLT.S LR13 {{ cr.lanes }} load ;;
    SUB LR13 LR13 {{ cr.lanes }} ; INC LR12 1 ;;
{% endfor %}
{% else %}
lane_reduce:
    BLT.S LR13 {{ cr.lanes }} load ;;
    SUB LR13 LR13 {{ cr.lanes }} ; INC LR12 1 ; B lane_reduce ;;
{% endif %}
load:
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
    MULT.EE LR13 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD6 7 ; INC LR14 1 ; INC LR15 1 ;;
    ADDBI LRD6 1 ; INC LR10 {{ ((in0_d0 * in0_d1) // in0_d2) * ((in0_d2 + 127) // 128) }} ; INC LR11 {{ (in0_d0 * in0_d1) % in0_d2 }} ;;
    BLT.S LR11 {{ cr.dim2 }} nowrap ;;
    SUB LR11 LR11 {{ cr.dim2 }} ; INC LR10 {{ (in0_d2 + 127) // 128 }} ;;
nowrap:
    BGE.S LR15 {{ cr.dim2 }} store_tail ;;
    BLT.S LR14 {{ cr.lanes }} element ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B block ;;
store_tail:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    INC LR3 1 ; INC LR5 {{ in0_d0 }} ;;
    BLT.S LR5 {{ cr.dim2 }} base_ok ;;
    SUB LR5 LR5 {{ cr.dim2 }} ; INC LR4 {{ (in0_d2 + 127) // 128 }} ;;
base_ok:
    BLT.S LR3 {{ cr.dim1 }} row ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.dim0 }} outer ;;
    HALT ;;
