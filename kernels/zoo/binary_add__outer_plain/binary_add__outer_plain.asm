{% macro add(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR5 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endmacro %}
{% if out0_d1 <= 128 and out0_d0 * out0_d2 * out0_d3 > 1 %}
{% macro fast(last=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.lane_tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.lane_tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lane_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if last %}; HALT{% else %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ cr.fast_limit }} fast_row{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
fast_row:
    {{ fast() }}
    {{ fast(true) }}
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 {{ cr.groups }} ;;
    SET LR2 CR0 ;;
    INC LR2 128 ;;
group:
{% if out0_d1 > 128 %}
    SET LR4 {{ cr.chunks }} ; DEC LR4 1 ;;
chunk:
    {{ add('CR15.L') }}
    DEC LR4 1 ;; 
    BNE LR4 CR0 chunk ;;
{% endif %}
    {{ add(cr.lane_tail ~ '.L') }}
    DEC LR3 1 ;;
    BNE LR3 CR0 group ;;
    HALT ;;
{% endif %}
