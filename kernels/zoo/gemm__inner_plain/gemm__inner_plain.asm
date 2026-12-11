{% set chunks = (s0_k + 127) // 128 %}
{% macro mac(prefetch, lane='LR3') %}
    MULT.RC.VE LR0 {{ lane }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if prefetch %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endif %}
{%- endmacro %}
    SET LR0 CR0 ; SET LR12 CR0 ; SET LR8 CR0 ;;
    DEC LR12 1 ;;
    SET LR7 LR12 ; SET LR5 LR12 ;;
row:
    SET LR4 CR0 ; SET LR11 {{ cr.blocks }} ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR6 LR5 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% for j in range(chunks) %}
{% set count = [128, s0_k - 128 * j] | min %}
    INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR3 LR12 ;;
{% if count > 1 %}
    SET LR9 CR0 ;;
    INC LR9 {{ count - 3 }} ;;
lane_{{ j }}:
    {{ mac(true) }} ; INC LR3 1 ; BLT.S LR3 LR9 lane_{{ j }} ;;
{% endif %}
    SET LR10 CR0 ;;
    INC LR10 {{ count - 1 }} ;;
    {{ mac(not loop.last, 'LR10') }} ;;
{% endfor %}
    INC LR7 1 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
{% if s0_n % 128 %}
    BEQ LR11 CR1 tail ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR7 ; INC LR4 1 ; DEC LR11 1 ; BNE LR11 CR1 tile ;;
    B next_row ;;
{% if s0_n % 128 %}
tail:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR7 ;;
{% endif %}
next_row:
    SET LR5 LR6 ; INC LR8 1 ; BLT.S LR8 {{cr.batch_size}} row ;;
    HALT ;;
