{% macro product(load, branch) %}
    MULT.VE LR0 {{ cr.top }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.base }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; {{ load }} {{ branch }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SUB LR2 LR2 CR1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ {{ cr.rows }} CR1 tail ;;
loop:
    {{ product('INC LR1 1 ; LD.MULT R0 LR1 ' ~ cr.in0 ~ ' ;', 'BLT.S LR1 ' ~ cr.end ~ ' loop') }}
tail:
    {{ product('', 'HALT') }}
