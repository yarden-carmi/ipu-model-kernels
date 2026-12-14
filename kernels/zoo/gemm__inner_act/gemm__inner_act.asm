{% macro load() %}LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(src, first=false, next=true, control='') %}
    MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% if next %} ; {{ load() }}{% endif %}{{ control }} ;;
{% endmacro %}
{% macro lanes(label, count, last) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 CR0 ;;
{% if count > 1 %}
{{ label }}:
{% endif %}
    {{ mac('LR3') }}
    {{ mac('LR3') }}
    {{ mac('LR3', control=' ; INC LR3 1 ; BLT.S LR3 ' ~ last ~ ' ' ~ label if count > 1 else '') }}
{% endmacro %}
{# The weight preload advances into the bias block after the final tap.
   Keep that block allocated even when the bias multiplications are skipped. #}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ; SET LR10 CR0 ;;
row:
    SET LR15 CR0 ; SET LR9 CR0 ;;
tile:
{% if bias %}
    ADD LR4 LR15 {{ cr.bias_offset }} ;;
    {{ load() }} ;;
{% for d in range(3) %}
    {{ mac('CR1', loop.first, not loop.last) }}
{% endfor %}
{% endif %}
    SET LR4 LR15 ; SET LR2 LR10 ; SET LR7 CR0 ;;
    DEC LR4 1 ; DEC LR2 1 ;;
    {{ load() }}{% if not bias %} ; MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST{% endif %} ;;
{% if k >= 128 %}
chunk:
    {{ lanes('full_lane', 128, cr.lane_last) }}
{% if k >= 256 %}
    INC LR7 1 ; BLT.S LR7 {{ cr.chunk_last }} chunk ;;
{% endif %}
{% endif %}
{% if k % 128 %}
    {{ lanes('tail_lane', k % 128, 'LR12') }}
{% endif %}
    BEQ LR9 {{ cr.channel_last }} last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; ADD LR15 LR15 {{ cr.coeff_step }} ; INC LR9 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.normal_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    ADD LR10 LR10 {{ cr.plane }} ; INC LR8 1 ; BLT.S LR8 {{ cr.groups }} row ;;
    HALT ;;
