{% set pack = [1, 128 // in0_d3] | max %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR0 1 ; DEC LR2 1 ; SET LR11 CR0 ;;
    SET LR14 CR0 ; SET LR12 CR0 ;;
channel:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; INC LR0 1 ;;
{% for g in range((in0_d2 + pack - 1) // pack) %}
    MULT.RC.VE LR14 LR11 0 LR14 {{ cr.sixtyfour }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% if not loop.last %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.sixtyfour }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; INC LR0 1 ; INC LR2 1 ;;
{% else %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lastds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR12 1 ; INC.MODP2 LR11 CR1 7 ;;
{% endif %}
{% endfor %}
    BNE LR11 CR0 nowrap ;;
    INC LR1 1 ;;
nowrap:
    BLT.S LR12 {{ cr.channels }} channel ;;
    HALT ;;
