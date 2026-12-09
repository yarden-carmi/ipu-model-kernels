{% macro mac(src, op='ACC.ADD') -%}
MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; {{ op }}
{%- endmacro %}
{% macro weight() -%}
LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1
{%- endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR9 CR0 ;;
    SET LR11 CR0 ; SET LR14 CR0 ; DEC LR3 1 ;;
    INC LR14 128 ;;
{% if n <= 128 and in0_d3 <= 128 %}
    LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR0 ; SET LR8 CR0 ;;
{% endif %}
batch_loop:
    SET LR12 CR0 ;;
y_loop:
    SET LR13 CR0 ;;
chunk_loop:
    SET LR1 CR0 ;;
pixel:
{% if not (n <= 128 and in0_d3 <= 128) %}
    SET LR8 CR0 ; SET LR6 CR0 ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
{% endif %}
{% if n > 128 %}tile:{% endif %}
    {{ mac('CR1', 'ACC.ADD.FIRST') }} ; {{ weight() }} ; SET LR5 LR9 ; SET LR2 CR0 ;;
{% if k <= 32 %}
{% for i in range(k) %}
    LD.MULT R0 LR5 {{ cr.in0 }}{% if not loop.first %} ; ADD LR5 LR5 {{ cr.pitch }}{% endif %} ;;
    {{ mac('LR1') }} ; {{ weight() }} ;;
{% if not (k == 24 and m > 1) or i < 12 %}
    {{ mac('LR1') }} ; {{ weight() }} ;;
{% endif %}
{% endfor %}
{% else %}
    SUB LR5 LR5 {{ cr.pitch }} ;;
reduction:
    LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.pitch }} ;;
    {{ mac('LR1') }} ; {{ weight() }} ;;
    {{ mac('LR1') }} ; {{ weight() }} ; INC LR2 1 ; BLT.S LR2 {{ cr.km1 }} reduction ;;
{% endif %}
{% if n > 128 %}
    BLT.S LR6 {{ cr.last }} store_full ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR1 1{% if n <= 128 and in0_d3 <= 128 %} ; LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR0 ; SET LR8 CR0{% endif %} ;;
    INC LR13 1 ; BLT.S LR13 {{ cr.width }} {{ 'pixel' if n <= 128 and in0_d3 <= 128 else 'check_chunk' }} ;;
    INC LR9 1 ; INC LR12 1 ; BLT.S LR12 {{ cr.height }} y_loop ;;
    ADD LR9 LR9 {{ cr.batch_pitch }} ; INC LR11 1 ; BLT.S LR11 {{ cr.batch }} batch_loop ;;
    HALT ;;
check_chunk:
    BLT.S LR1 LR14 pixel ;;
    INC LR9 1 ; B chunk_loop ;;
{% if n > 128 %}
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR6 1 ; B tile ;;
{% endif %}
