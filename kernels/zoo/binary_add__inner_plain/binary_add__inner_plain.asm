# Keep the broadcast chunk in R1 across all logical rows. Load each
# matrix chunk one word before consuming it, without changing its layout.
{% macro sweep(label, ds) %}
    SET LR3 CR0 ; SET LR4 LR1 ; LD.MULT R1 LR1 {{ cr.in1 }} ;;
{{ label }}:
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; SET LR5 LR4 ; ADD LR4 LR4 {{ cr.chunks }} ; INC LR3 1 ; BLT.S LR3 {{ cr.last_row }} {{ label }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; BEQ {{ cr.last_chunk }} CR0 tail ;;
full:
    {{ sweep('full_rows', 'CR15.L') }}
    INC LR1 1 ; BLT.S LR1 {{ cr.penultimate_chunk }} full ;;
tail:
    {{ sweep('tail_rows', cr.tail ~ '.L') }}
    HALT ;;
