{% macro mac(src, op='ACC.ADD') -%}
MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.tail_ds if n <= 128 else cr.full_ds }}.L {{ cr.qf_in0 }}.L ; {{ op }}
{%- endmacro %}
{% macro weight() -%}
LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1
{%- endmacro %}
{% macro slot(s) %}
    SET LR13 CR0 ; SET LR14 LR9 ; SET LR1 CR0 ;;
    SET LR3 LR4 ;;
    DEC LR3 1 ;;
{% if s %}
    INC LR14 {{ in0_d2 // 128 }} ; INC LR1 {{ in0_d2 % 128 }} ;;
{% endif %}
y_{{s}}:
    SET LR8 CR0 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
tile_{{s}}:
    {{ mac('CR1', 'ACC.ADD.FIRST') }} ; {{ weight() }} ; SET LR5 LR14 ; SET LR2 CR0 ;;
    SUB LR5 LR5 {{ cr.pitch }} ;;
{% if k <= 32 %}
{% for i in range(k) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.pitch }} ;;
    {{ mac('LR1') }} ; {{ weight() }} ;;
    {{ mac('LR1') }} ; {{ weight() }} ;;
{% endfor %}
{% else %}
reduce_{{s}}:
    LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.pitch }} ;;
    {{ mac('LR1') }} ; {{ weight() }} ;;
    {{ mac('LR1') }} ; {{ weight() }} ; INC LR2 1 ; BLT.S LR2 LR15 reduce_{{s}} ;;
{% endif %}
{% if n > 128 %}
    BLT.S LR6 {{ cr.last }} full_{{s}} ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR13 1 ; INC.MODP2 LR1 CR1 7 ; BLT.S LR13 {{ cr.pixels_last }} next_{{s}} ;;
    B end_{{s}} ;;
next_{{s}}:
    ADD LR3 LR3 {{ cr.km1 }} ;;
    DEC LR3 1 ;;
    BNE LR1 CR0 y_{{s}} ;;
    INC LR14 1 ; B y_{{s}} ;;
{% if n > 128 %}
full_{{s}}:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR6 1 ; B tile_{{s}} ;;
{% endif %}
end_{{s}}:
    INC LR4 {{ (n + 127) // 128 }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR9 CR0 ;;
    SET LR11 CR0 ; SET LR15 CR0 ;;
    SET LR15 {{ cr.reduce_last }} ;;
batch:
    SET LR12 CR0 ; SET LR7 CR0 ;;
    INC LR7 {{ (in0_d3 + 1) // 2 - 1 }} ;;
pair:
    {{ slot(0) }}
{% if in0_d3 % 2 %}
    BEQ LR12 LR7 pair_done ;;
{% endif %}
    {{ slot(1) }}
pair_done:
    INC LR9 {{ (in0_d2 * 2 + 127) // 128 }} ; INC LR12 1 ; BLT.S LR12 LR7 pair ;;
    ADD LR9 LR9 {{ cr.batch_skip }} ; INC LR11 1 ;;
    {% if in0_d0 > 1 %}
    SET LR10 CR0 ;
skip_output:
    ADD LR4 LR4 {{ cr.km1 }} ; INC LR10 1 ; BLT.S LR10 {{ cr.pixels_last }} skip_output ;;
    {% endif %}
    {% if in0_d0 > 1 %}SET LR10 CR0 ; INC LR10 {{ in0_d0 }} ; BLT.S LR11 LR10 batch ;;{% endif %}
    HALT ;;
