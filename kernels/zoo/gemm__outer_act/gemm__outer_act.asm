{% macro mac(src, op='ACC.ADD') -%}
MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; {{ op }}
{%- endmacro %}
{% macro weight() -%}
LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1
{%- endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR9 CR0 ;;
    SET LR4 CR0 ; DEC LR3 1 ;;
pixel:
    SET LR8 CR0 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
tile:
    {{ mac('CR1', 'ACC.ADD.FIRST') }} ; {{ weight() }} ; SET LR5 LR9 ;;
{% for chunk in range((k + 127) // 128) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR1 CR0 ; SET LR10 CR0 ;;
    INC LR5 1 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
    INC LR10 {{ [127, k - 128 * chunk - 1] | min }} ;;
{% if k <= 32 %}
{% for i in range(k) %}
    {{ mac('LR1') }} ; {{ weight() }} ; INC LR2 1 ;;
    {{ mac('LR2') }} ; {{ weight() }} ; INC LR1 1 ;;
{% endfor %}
{% else %}
lane_{{ chunk }}:
    {{ mac('LR1') }} ; {{ weight() }} ; INC LR2 1 ;;
    {{ mac('LR2') }} ; {{ weight() }} ; INC LR1 1 ; BLT.S LR1 LR10 lane_{{ chunk }} ;;
{% endif %}
{% endfor %}
{% if n > 128 %}
    BLT.S LR6 {{ cr.last }} store_full ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR4 1 ; ADD LR9 LR9 {{ cr.pitch }} ; BLT.S LR4 {{ cr.pixels_last }} pixel ;;
    HALT ;;
{% if n > 128 %}
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR6 1 ; B tile ;;
{% endif %}
