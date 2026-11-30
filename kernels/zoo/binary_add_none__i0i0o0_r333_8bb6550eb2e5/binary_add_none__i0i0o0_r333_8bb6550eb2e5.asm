// The input view is column-major over the stored row-major tensor.  LR8:LR9
// holds its starting physical row and lane; LR6:LR7 walks the current row.
outer:
    SET LR8 LR10 ; SET LR9 LR11 ; SET LR12 CR0 ;;
position:
    SET LR6 LR8 ; SET LR7 LR9 ; SET LR5 CR0 ;;
    SET LR3 CR0 ;;
{% if out0_d0 <= 32 and (in0_d1 * in0_d2) % out0_d0 == 0 %}
{% macro gather_lane(first) %}
    LD.MULT R0 LR6 {{ cr.in0 }} {% if not first %}; ADD LR3 LR3 {{ cr.lane_step }}{% endif %} ;;
    MULT.EE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR6 1 ;;
{% endmacro %}
{% for a in range(out0_d0) %}{{ gather_lane(a == 0) }}{% endfor %}
{% else %}
gather:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
    INC LR6 1 ; INC LR5 1 ; ADD LR3 LR3 {{ cr.lane_step }} ;;
    BLT.S LR6 {{ cr.plane }} gather_nowrap ;;
    SET LR6 CR0 ; INC LR7 1 ;;
gather_nowrap:
    BLT.S LR5 {{ cr.out0_d0 }} gather ;;
{% endif %}
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    ADD LR8 LR8 {{ cr.step }} ; INC LR12 1 ; INC LR4 1 ;;
normalize_c:
    BLT.S LR8 {{ cr.plane }} normalized_c ;;
    SUB LR8 LR8 {{ cr.plane }} ; INC LR9 1 ; B normalize_c ;;
normalized_c:
    BLT.S LR12 {{ cr.out0_d2 }} position ;;
    ADD LR10 LR10 {{ cr.out0_d0 }} ; INC LR13 1 ;;
normalize_b:
    BLT.S LR10 {{ cr.plane }} normalized_b ;;
    SUB LR10 LR10 {{ cr.plane }} ; INC LR11 1 ; B normalize_b ;;
normalized_b:
    BLT.S LR13 {{ cr.out0_d1 }} outer ;;
    HALT ;;
