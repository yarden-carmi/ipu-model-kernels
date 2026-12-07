{# LR5 points at channel zero of the current input stripe. #}
{% macro coeff_load() -%}
LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1
{%- endmacro %}
{% macro mac(src, op='ACC.ADD') -%}
MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; {{ op }}
{%- endmacro %}
{% macro store(ds, next) -%}
ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; {{ next }} ;;
{%- endmacro %}

    SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    DEC LR3 1 ; SET LR11 {{ cr.in0_d0 }} ;;
{% if m > 1 and k <= 32 and in0_d3 <= 32 and n <= 128 %}
    {# Reserve slot 128 for the bias, reused for every pixel. #}
    SET LR1 CR0 ;;
    INC LR1 128 ;;
    LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR1 ;;
{% endif %}
batch:
    SET LR10 {{ cr.pitch }} ;;
stripe:
    SET LR9 CR0 ;;
pixel:
{% if m > 1 and k <= 32 and in0_d3 <= 32 and n <= 128 %}
    SUB LR2 LR5 {{ cr.pitch }} ; SET LR8 CR0 ;;
    MULT.RC.VE LR1 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.pitch }} ;;
{% for channel in range(k) %}
    {{ coeff_load() }}{% if loop.last %} ; SET LR4 LR9{% endif %} ;;
{% if loop.last %}
    {{ mac('LR4') }} ; {{ store(cr.tail_ds, 'INC LR9 1 ; BLT.S LR9 ' ~ cr.group_last ~ ' pixel') }}
{% else %}
    {{ mac('LR9') }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.pitch }} ;;
{% endif %}
{% endfor %}
{% else %}
    SET LR8 CR0 ; SET LR6 CR0 ;;
    DEC LR8 1 ;;
block:
    {% if k <= 32 %}SUB LR2 LR5 {{ cr.pitch }}{% else %}SET LR2 LR5{% endif %} ; SET LR7 {{ cr.k }} ; {{ coeff_load() }} ;;
    {{ mac('CR1', 'ACC.ADD.FIRST') }} ; {{ coeff_load() }} ;;
    {{ mac('CR1') }} {% if k <= 32 %}; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.pitch }}{% endif %} ;;
{% if k <= 32 %}
{% for channel in range(k) %}
    {{ coeff_load() }} ;;
    {{ mac('LR9') }} ; {{ coeff_load() }} ;;
    {{ mac('LR9') }}{% if not loop.last %} ; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.pitch }}{% endif %} ;;
{% endfor %}
{% else %}
channel:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    {{ coeff_load() }} ;;
    {{ mac('LR9') }} ; {{ coeff_load() }} ; ADD LR2 LR2 {{ cr.pitch }} ; DEC LR7 1 ;;
    {{ mac('LR9') }} ; BNE LR7 CR0 channel ;;
{% endif %}
    BLT.S LR6 {{ cr.last }} store_full ;;
    {{ store(cr.tail_ds, 'INC LR9 1') }}
    BLT.S LR9 {{ cr.group }} pixel ;;
{% endif %}
    INC LR5 1 ; DEC LR10 1 ; BNE LR10 CR1 stripe ;;
    ADD LR5 LR5 {{ cr.batch_skip }} ; DEC LR11 1 ; BNE LR11 CR1 batch ;;
    HALT ;;
{% if not (m > 1 and k <= 32 and in0_d3 <= 32 and n <= 128) %}
store_full:
    {{ store(cr.full_ds, 'INC LR6 1 ; B block') }}
{% endif %}
