{# Traverse a sample block across all output channels. Stores step over
   the other sample blocks so the external row order stays unchanged. #}
{% macro tap() %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1
{%- endmacro %}
{% macro reduce(count, label) %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
{% if count > 1 %}
    {# Fold counter setup into the first tap; the loop starts at tap 1. #}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR4 LR4 {{ cr.blocks }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 {% if count > 2 %}; INC LR7 {{ count - 3 }}{% endif %} ;;
{% if count > 2 %}
{{ label }}:
    {{ tap() }} ; ADD LR4 LR4 {{ cr.blocks }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; BLT.S LR6 LR7 {{ label }} ;;
{% endif %}
{% endif %}
{% endmacro %}

{% macro channels(label, ds) %}
{{ label }}:
    LD.MULT R0 LR2 {{ cr.coeff }} ; SET LR4 LR11 ;;
{{ label }}_next:
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.coeff }} ; INC LR2 1 ; DEC LR5 1 {% if k > 256 %}; SET LR8 {{ cr.groups }}{% endif %} ;;
{% if k > 128 %}
{{ label }}_group:
    {{ reduce(128, label ~ '_inner') }}
    {{ tap() }} ; ADD LR4 LR4 {{ cr.blocks }} ; LD.MULT R0 LR2 {{ cr.coeff }} ; INC LR2 1 {% if k > 256 %}; DEC LR8 1 ; BNE LR8 CR1 {{ label }}_group{% endif %} ;;
{% endif %}
    {{ reduce((k - 1) % 128 + 1, label ~ '_tail') }}
    {# The final tap also prefetches the next channel's bias. The coefficient
       stream has a guard row for the last channel's unused prefetch. #}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR2 1 ; ADD LR9 LR9 {{ cr.blocks }} ; SET LR4 LR11 ; LD.MULT R0 LR2 {{ cr.coeff }} ; ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; BNE LR5 CR0 {{ label }}_next ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ; SET LR13 CR0 ; SET LR14 {{ cr.in0_d0 }} ;;
{% for i in range(5) %}
    {% if i %}INC LR1 1 ; {% else %}SET LR3 {{ cr.last_tap }} ; {% endif %}LD.LUT {{ i }} {{ cr.lut }} LR1 ;;
{% endfor %}
batch:
    SET LR10 LR9 ; SET LR11 LR13 ; SET LR12 {{ cr.blocks }} ;;
block:
    INC LR10 1 ; SET LR2 CR0 ; SET LR5 {{ cr.n }} ;;
    SUB LR9 LR10 {{ cr.blocks }} ; BNE LR12 CR1 full_channel ;;
    {{ channels('tail_channel', cr.tail) }}
    ADD LR13 LR13 {{ cr.batch_rows }} ; DEC LR14 1 ; BNE LR14 CR1 batch ;;
    HALT ;;
    {{ channels('full_channel', cr.full) }}
    INC LR11 1 ; DEC LR12 1 ; B block ;;
