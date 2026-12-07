{% macro spatial_coarse() %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR5 1 ;;
{% endmacro %}
{% macro bias_pair() %}
    LD.MULT.CYCLIC LR1 {{ cr.coeff }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.coeff }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endmacro %}
{# Retain two residual rows so unpacking does not lose small channel results. #}
{% macro split_store(ds) %}
    ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.packed }} LR0 ; SET LR12 CR0 ;;
    LD.MULT R0 LR0 {{ cr.packed }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.packed }} LR12 ; INC LR12 1 ;;
    LD.MULT R0 LR12 {{ cr.packed }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.packed }} LR12 ; INC LR12 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ;;
    DEC LR8 1 ;;
{% if m == 1 %}
    SET LR1 CR0 ; SET LR7 CR0 ;;
    DEC LR1 1 ;;
tile:
    {{ bias_pair() }}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR2 CR0 ; SET LR3 {{ cr.reduction }} ;;
    BEQ LR3 CR1 scalar_final ;;
scalar_mac:
    LD.MULT.CYCLIC LR1 {{ cr.coeff }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR1 {{ cr.coeff }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR3 1 ; BNE LR3 {{ cr.two }} scalar_mac ;;
scalar_final:
    LD.MULT.CYCLIC LR1 {{ cr.coeff }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR1 {{ cr.coeff }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; SET LR4 CR0 ; SET LR5 {{ cr.n }} ;;
    SUB LR5 LR5 LR7 ; INC LR4 128 ;;
    BLT.S LR5 LR4 tail ;;
    {{ split_store(cr.full) }}
    B unpack ;;
tail:
    SET LR4 LR5 ;;
    {{ split_store(cr.tail) }}
unpack:
    LD.MULT R1 LR12 {{ cr.packed }} ; SET LR6 CR0 ; INC LR4 127 ;;
    DEC LR6 1 ; SET LR11 CR1 ; SET LR13 CR0 ;;
    INC LR13 127 ; LD.MULT R0 LR0 {{ cr.packed }} ;;
emit:
    MULT.EE LR6 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; INC LR6 1 ; LD.MULT R0 LR11 {{ cr.packed }} ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ; INC LR13 1 ; LD.MULT R0 LR0 {{ cr.packed }} ;;
    MULT.EE LR13 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.outmask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ; INC LR7 1 ; BLT.S LR13 LR4 emit ;;
    BLT.S LR7 {{ cr.n }} tile ;;
{% else %}
    SET LR7 CR0 ;;
    DEC LR7 1 ;;
spatial_row:
    SET LR1 CR0 ; SET LR10 {{ cr.n }} ;;
    DEC LR1 1 ;;
channel:
    {{ bias_pair() }}
    SET LR2 LR7 ;;
{% for c in range((k + 127) // 128) %}
{% set count = [128, k - c * 128] | min %}
    LD.MULT R0 LR1 {{ cr.coeff }} ; INC LR1 1 ; SET LR3 CR0 ;;
    LD.MULT R1 LR1 {{ cr.coeff }} ; INC LR1 1 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; INC LR5 127 ; DEC LR3 1 ;;
{% if count > 1 %}
    INC LR4 {{ count - 2 }} ;;
spatial_mac_{{ c }}:
    {{ spatial_coarse() }}
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; BLT.S LR3 LR4 spatial_mac_{{ c }} ;;
{% endif %}
    {{ spatial_coarse() }}
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.two }} LR8 ; INC LR8 1 ; DEC LR10 1 ; BNE LR10 CR1 channel ;;
    SET LR7 LR2 ; BNE LR2 {{ cr.lastrow }} spatial_row ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR14 {{ cr.n }} ;;
    DEC LR8 1 ; DEC LR14 1 ;;
transpose_channel:
    SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR11 {{ (out0_d3 + 3) // 4 }} ;;
transpose_group:
{% for row in range((4 * out0_d2 + 127) // 128) %}
{% for slot in range(4) %}
{% set start = [0, row * 128 - slot * out0_d2] | max %}
{% set end = [out0_d2, (row + 1) * 128 - slot * out0_d2] | min %}
{% if end > start %}
    SET LR1 LR9 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR2 1 ;;
    SUB LR1 LR1 {{ cr.n }} ;;
{% for i in range((start * n) // 127) %}    INC LR1 127 ;; {% endfor %}
    INC LR1 {{ (start * n) % 127 }} ; INC LR2 {{ slot * out0_d2 + start - row * 128 }} ; INC LR3 {{ end - start }} ;;
    SET LR4 LR10 ;;
    INC LR4 {{ slot }} ;;
transpose_{{ row }}_{{ slot }}:
    LD.MULT R0 LR1 {{ cr.two }} ; ADD LR1 LR1 {{ cr.n }} ;;
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.tail }}.L ; INC LR2 1 ; DEC LR3 1 ; BNE LR3 CR1 transpose_{{ row }}_{{ slot }} ;;
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.outmask if loop.last else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ;;
{% endfor %}
    INC LR10 4 ; DEC LR11 1 ; BNE LR11 CR1 transpose_group ;;
    INC LR9 1 ; BLT.S LR9 LR14 transpose_channel ;;
{% endif %}
    HALT ;;
