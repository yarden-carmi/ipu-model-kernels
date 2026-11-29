{% macro add_row(mask, branch='') %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {{ branch }} ;;
{% endmacro %}
    INC LR2 128 ;;
{% if out0_d2 > (128 // out0_d3) and out0_d2 % (128 // out0_d3) != 0 %}
    SET LR3 {{ cr.width }} ;;
loop:
    BEQ LR3 CR0 tail ;;
    {{ add_row(cr.mask ~ '.L') }}
    DEC LR3 1 ; BLT.S LR4 {{ cr.limit }} loop ;;
    HALT ;;
tail:
    {{ add_row(cr.tail ~ '.L') }}
    SET LR3 {{ cr.width }} ; BLT.S LR4 {{ cr.limit }} loop ;;
    HALT ;;
{% else %}
loop:
    {{ add_row(cr.mask ~ '.L', '; BLT.S LR4 ' ~ cr.limit ~ ' loop') }}
    HALT ;;
{% endif %}
