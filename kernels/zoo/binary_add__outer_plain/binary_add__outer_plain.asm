{% macro row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR6 {{ cr.half }} 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    LD.LUT 0 {{ cr.lut_exp2 }} LR3 ;;
    INC LR3 1 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR3 ;;
    INC LR3 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR3 ;;
    INC LR3 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR3 ;;
    INC LR3 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR3 ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 CR15.L {{ cr.qf_in0 }}.L {{ cr.unit }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.unit }} ; INC LR6 128 ;;
{% set nrows = in0_d0 * in0_d1 * in0_d3 * ((in0_d2 + 127) // 128) %}
{% set nchunks = (in0_d2 + 127) // 128 %}
{% if nrows <= 32 %}
{% for r in range(nrows) %}
    {{ row(cr.tail ~ '.L' if r % nchunks == nchunks - 1 else 'CR15.L') }}
{% endfor %}
    HALT ;;
{% else %}
loop:
    BEQ LR2 {{ cr.last }} last ;;
    {{ row('CR15.L') }}
    INC LR2 1 ; B loop ;;
last:
    {{ row(cr.tail ~ '.L') }}
    SET LR2 CR0 ; BLT.S LR1 {{ cr.rows }} loop ;;
    HALT ;;
{% endif %}
