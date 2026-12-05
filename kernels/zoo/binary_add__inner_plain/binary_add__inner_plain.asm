{# Keep one broadcast chunk in R1 while walking the input rows in R0. #}
{% macro add_rows(label, ds, tail=false) %}
    LD.MULT R1 LR4 {{ cr.in1 }} ; SET LR1 LR4 ; SET LR3 CR0 ;;
{{ label }}:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 LR1 ; ADD LR1 LR1 {{ cr.chunks }} ; BEQ LR3 {{ cr.last_row }} {{ label }}_end ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR3 1 ; BLT.S LR3 {{ cr.last_row }} {{ label }} ;;
{{ label }}_end:
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 {% if tail %}; HALT {% else %}; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR4 {{ cr.penultimate_chunk }} full {% endif %};;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    INC LR2 128 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ {{ cr.last_chunk }} CR0 tail ;;
full:
{{ add_rows('full_row', 'CR15.L') }}
tail:
{{ add_rows('tail_row', cr.tail ~ '.L', true) }}
