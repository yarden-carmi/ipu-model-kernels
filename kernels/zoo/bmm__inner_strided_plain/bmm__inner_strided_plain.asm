{# A is read in the producer's packed-head layout. Each RHS row supplies
   an output tile, and the bias is accumulated before the only store. #}
{% macro tile(tag, width) %}
    ADD LR8 LR2 LR7 ; SET LR9 LR1 ; SET LR12 {{ cr.s0_k }} ;;
{% if 128 % s0_k %}
    SET LR11 LR5 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
{% endif %}
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR15 ; DEC LR12 2 ;;
{% if s0_k == 1 %}
    {{ mac(width, true) }} LD.MULT R1 LR4 {{ cr.bias }} ;;
{% else %}
    {{ mac(width, true) }} {{ rhs_next() }} ;;
{% if s0_k > 2 %}
{{ tag }}_reduce:
{% if 128 % s0_k %}
    {{ next_a(tag ~ '_mid') }}
{% endif %}
    {{ mac(width) }} {% if 128 % s0_k == 0 %} INC LR9 1 ; {% endif %} {{ rhs_next() }} ; DEC LR12 1 ; BGT.S LR12 CR1 {{ tag }}_reduce ;;
{% endif %}
{% if 128 % s0_k %}
    {{ next_a(tag ~ '_last') }}
{% endif %}
    {{ mac(width) }} {% if 128 % s0_k == 0 %} INC LR9 1 ; {% endif %} LD.MULT R1 LR4 {{ cr.bias }} ;;
{% endif %}
    MULT.VE LR6 CR1 0 LR15 {{ cr.width }}.{{ width }} {{ cr.qf_bias }}.L ; ACC.ADD ; SET LR11 LR4 ; INC LR4 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.{{ width }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
{% endmacro %}

{% macro mac(width, first=false) -%}
    MULT.RC.VE LR15 LR9 0 LR15 {{ cr.width }}.{{ width }} {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro rhs_next() -%}
    ADD LR8 LR8 {{ cr.tiles }} ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR15
{%- endmacro %}
{% macro next_a(tag) %}
    INC.MODP2 LR9 CR1 7 ;;
    BNE LR9 CR0 {{ tag }} ;;
    INC LR11 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
{{ tag }}:
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR15 CR0 ;;
    SET LR6 CR0 ;;
    INC LR6 128 ;;
head:
    SET LR5 LR0 ; SET LR10 {{ cr.s0_m }} ;;
row:
    SET LR7 CR0 ; SET LR13 {{ cr.tiles }} {% if 128 % s0_k == 0 %}; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
{% if s0_n > 128 %}
full_tile:
    {{ tile('full', 'L') }}
    INC LR7 1 ; DEC LR13 1 ;;
    BGT.S LR13 CR1 full_tile ;;
{% endif %}
    {{ tile('tail', 'H') }}
    ADD LR5 LR5 {{ cr.arows }} ; DEC LR10 1 ; BGT.S LR10 CR1 row ;;
    INC LR3 1 ; ADD LR2 LR2 LR14 ; ADD LR1 LR1 {{ cr.s0_k }} ;;
    BEQ LR3 {{ cr.s0_b }} done ;;
normalize:
    BLT.S LR1 LR6 head ;;
    DEC LR1 128 ; INC LR0 1 ; B normalize ;;
done:
    HALT ;;
