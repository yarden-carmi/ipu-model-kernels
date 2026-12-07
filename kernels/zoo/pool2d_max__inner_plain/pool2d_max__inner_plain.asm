{% set tiles = (in0_d3 + 127) // 128 %}
{% set ds = cr.full ~ '.L' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% macro tap(idx, first=false) %}
    MULT.RC.VE {{ idx }} CR1 0 LR0 {{ ds }} {{ q }} ; ACC.MAX{% if first %}.FIRST{% endif %}
{%- endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR2 {{ tiles }} ; INC LR3 128 ; INC LR4 129 ;;
    SET LR6 CR1 ; SET LR7 CR1 ; SET LR8 CR0 ;;
    INC LR7 1 ;;
row:
{% for tile in range(tiles) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {{ tap('LR0', true) }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR3 ;;
    {{ tap('LR6') }} ; INC LR1 1 ; INC LR2 1 ;;
    {{ tap('LR3') }} ;;
    {{ tap('LR4') }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.pooled }} {{ 'LR0' if tile == 0 else 'LR6' }} ;;
{% endfor %}
    {# ACC.STRIDE reads MULT_RES, not the accumulated maximum. Re-read only
       the current output row's maxima, in the original input format. #}
    LD.MULT.CYCLIC LR0 {{ cr.pooled }} LR0 ;;
{% for tile in range(tiles) %}
    MULT.RC.VE {{ 'LR0' if tile == 0 else 'LR3' }} CR1 0 LR0 {{ ds }} {{ q }} ; ACC.STRIDE 64 on off {{ 'LR0' if tile == 0 else 'LR7' }}{% if not loop.last %} ; LD.MULT.CYCLIC LR6 {{ cr.pooled }} LR3{% else %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR1 {{ tiles }} ; INC LR2 {{ tiles }}{% endif %} ;;
{% endfor %}
    INC LR8 1 ; BLT.S LR8 {{ cr.last_row }} row ;;
    HALT ;;
