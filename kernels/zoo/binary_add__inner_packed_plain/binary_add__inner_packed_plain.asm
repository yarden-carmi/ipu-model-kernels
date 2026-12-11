{% macro add_row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endmacro %}
    SET LR2 {{ cr.groups }} ;;
group:
{% if (out0_d3 * 4 + 127) // 128 > 33 %}
    SET LR3 {{ cr.group_rows }} ;;
    DEC LR3 1 ;;
row:
    {{ add_row(cr.full ~ '.L') }}
    DEC LR3 1 ;; 
    BNE LR3 CR0 row ;;
{% else %}
{% for i in range((out0_d3 * 4 + 127) // 128 - 1) %}
    {{ add_row(cr.full ~ '.L') }}
{% endfor %}
{% endif %}
    {{ add_row(cr.packed_tail ~ '.L') }}
    DEC LR2 1 ;;
    BNE LR2 CR0 group ;;
    HALT ;;
