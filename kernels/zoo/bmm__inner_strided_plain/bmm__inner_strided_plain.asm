{# Stream N tiles of the transposed key view. The query stays in R0. #}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro load_key() -%}
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;
{%- endmacro %}
{% macro finish(half) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.width }}.{{ half }} {{ cr.qf_bias }}.L ; ACC.ADD ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
{% macro dot(tag) %}
    ADD LR8 LR3 LR10 ; SET LR9 LR2 ; SET LR11 {{ cr.s0_k }} ;;
    SET LR12 LR6 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {{ load_key() }} {% if s0_k > 1 and 128 % s0_k == 0 %} DEC LR11 2 ; DEC LR9 1 ; {% endif %} ;;
    {% if s0_k == 1 %}
    {{ mac(true) }} LD.MULT R0 LR4 {{ cr.bias }} ;;
    {% elif 128 % s0_k == 0 %}
    {{ mac(true) }} {{ load_key() }} ADD LR8 LR8 {{ cr.tiles }} ; INC LR9 1 ;;
    {% if s0_k > 2 %}
reduce_{{ tag }}:
    {{ mac() }} {{ load_key() }} ADD LR8 LR8 {{ cr.tiles }} ; INC LR9 1 ; DEC LR11 1 ; BGT.S LR11 CR1 reduce_{{ tag }} ;;
    {% endif %}
    {{ mac() }} INC LR9 1 ; LD.MULT R0 LR4 {{ cr.bias }} ;;
    {% else %}
    {{ mac(true) }} DEC LR11 1 ; B advance_{{ tag }} ;;
reduce_{{ tag }}:
    {{ mac() }} DEC LR11 1 ; BEQ LR11 CR1 bias_load_{{ tag }} ;;
advance_{{ tag }}:
    {{ load_key() }} ADD LR8 LR8 {{ cr.tiles }} ; INC.MODP2 LR9 CR1 7 ;;
    BNE LR9 CR0 reduce_{{ tag }} ;;
    INC LR12 1 ;;
    LD.MULT R0 LR12 {{ cr.in0 }} ; B reduce_{{ tag }} ;;
bias_load_{{ tag }}:
    LD.MULT R0 LR4 {{ cr.bias }} ;;
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
head:
    SET LR6 LR1 ; SET LR7 CR0 ;;
row:
    SET LR10 CR0 ;;
    {% set count = (s0_n + 127) // 128 %}
    {% if count <= 32 and (count <= 16 or 128 % s0_k == 0) %}
    {% for t in range(count) %}
    {{ dot(t) }}
    {{ finish('H' if loop.last else 'L') }}
    {% if not loop.last %} INC LR10 1 ; INC LR4 1 ;; {% endif %}
    {% endfor %}
    {% else %}
tile:
    {{ dot('loop') }}
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.tiles }} full ;;
    {{ finish('H') }}
    {% endif %}
    ADD LR6 LR6 {{ cr.arows }} ; INC LR7 1 ; INC LR4 1 ;;
    BLT.S LR7 {{ cr.s0_m }} row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.s0_b }} done ;;
    ADD LR2 LR2 {{ cr.s0_k }} ; SET LR13 CR0 ; ADD LR3 LR3 LR14 ;;
    INC LR13 128 ;;
normalize:
    BLT.S LR2 LR13 head ;;
    DEC LR2 128 ; INC LR1 1 ; B normalize ;;
    {% if not (count <= 32 and (count <= 16 or 128 % s0_k == 0)) %}
full:
    {{ finish('L') }}
    INC LR4 1 ; B tile ;;
    {% endif %}
done:
    HALT ;;
