{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set full = cr.out_ds ~ '.L' %}
{% set tail = cr.out_ds ~ '.H' %}
{% macro tap(ptr, lane, extra='') %}
    LD.MULT R0 {{ ptr }} {{ cr.in0 }} ;;
    MULT.RC.VE LR0 {{ lane }} 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 {{ lane }} 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 {{ extra }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    DEC LR11 1 ;;
{% for i in range(5) %}
    {% if i %}INC LR0 1 ;{% endif %} LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ;;
batch:
    SET LR14 LR12 ; ADD LR15 LR12 {{ cr.odd_row }} ; SET LR10 CR0 ;;
    SET LR7 CR0 ; SET LR8 {{ cr.odd_lane }} ;;
pixel:
    SET LR4 CR0 ; SET LR9 CR0 ;;
channel:
    LD.MULT R0 LR4 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ;;
    SET LR2 LR14 ; SET LR3 LR15 ; SET LR6 CR0 ;;
{% if k >= 2 %}
pair:
    {{ tap('LR2', 'LR7', '; ADD LR2 LR2 ' ~ cr.pitch) }}
    {{ tap('LR3', 'LR8', '; ADD LR3 LR3 ' ~ cr.pitch ~ ' ; INC LR6 1' ~ (' ; BLT.S LR6 ' ~ cr.pair_last ~ ' pair' if k >= 4 else '')) }}
{% endif %}
{% if k % 2 %}
    {{ tap('LR2', 'LR7') }}
{% endif %}
    {# The next coefficient row is either the next bias or the final guard. #}
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.MAX ; INC LR9 1 ;;
    BEQ LR9 {{ cr.tiles }} store_tail ;;
    ACTIVATE.QUANTIZE generic {{ full }} {{ oq }} {{ cr.out0 }} LR11 ; INC LR11 1 ; B channel ;;
store_tail:
    ACTIVATE.QUANTIZE generic {{ tail }} {{ oq }} {{ cr.out0 }} LR11 ; INC LR11 1 ; INC LR10 1 ;;
    BEQ LR10 LR1 next_batch ;;
    INC.MODP2 LR7 CR1 7 ; INC.MODP2 LR8 CR1 7 ;;
    BNE LR7 CR0 odd_wrap ;;
    INC LR14 1 ;;
odd_wrap:
    BNE LR8 CR0 pixel ;;
    INC LR15 1 ; B pixel ;;
next_batch:
    ADD LR12 LR12 {{ cr.batch_pitch }} ; DEC LR13 1 ;;
    BNE LR13 CR0 batch ;;
    HALT ;;
