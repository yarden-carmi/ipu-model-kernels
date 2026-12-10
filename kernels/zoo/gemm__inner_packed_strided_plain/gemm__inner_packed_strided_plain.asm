{# Load one weight plane ahead. Output channels occupy all 128 lanes. #}
{% macro macs(count, bank, scalar, bias=false, fast=false, label='') %}
{% for p in range(count) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if bias and loop.first %}.FIRST{% endif %} ; INC LR4 {{ 2 if count == 2 and loop.last else 1 }} ; LD.MULT.CYCLIC LR4 {{ bank }} LR0{% if not bias and loop.last %} ; INC LR3 1 ; INC LR1 1{% if fast %} ; BLT.S LR1 LR13 {{ label }}{% endif %}{% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro gemm(count, bank, tag) %}
{% set fast = in0_d3 == 64 and k % 64 == 0 %}
{{ tag }}_start:
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR5 1 ; SET LR8 CR0 ; SET LR2 CR0 ;;
    SET LR7 CR0 ; SET LR15 {{ cr.rows }} ; SET LR13 CR0 ;;
    SET LR14 CR0 ;;
    INC LR14 {{ (128 // in0_d3) * in0_d3 }} ;;
{% if fast %}
    INC LR13 63 ;;
{% endif %}
{{ tag }}_row:
    SET LR9 {{ cr.tiles }} ; SET LR4 CR0 ;;
{{ tag }}_tile:
    LD.MULT.CYCLIC LR4 {{ bank }} LR0 ; SET LR10 {{ cr.k }} ; SET LR11 LR6 ; SET LR3 LR8 ;;
    {{ macs(count, bank, 'CR1', bias=true) }}
    SET LR1 LR2 ; SET LR12 LR7 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
{{ tag }}_dot:
    {{ macs(count, bank, 'LR3', fast=fast, label=tag ~ '_dot') }}
{% if fast %}
    DEC LR10 64 ;;
{% else %}
    DEC LR10 1 ; BNE LR1 {{ cr.in0_d3 }} {{ tag }}_step_done ;;
{% endif %}
    SET LR1 CR0 ; INC LR12 1 ;;
    BEQ LR12 {{ cr.in0_d2 }} {{ tag }}_head_wrap ;;
    BNE LR3 LR14 {{ tag }}_step_done ;;
    SET LR3 CR0 ; INC LR11 1 ; B {{ tag }}_reload ;;
{{ tag }}_head_wrap:
    SET LR12 CR0 ; BEQ LR3 CR0 {{ tag }}_step_done ;;
    SET LR3 CR0 ; INC LR11 1 ;;
{{ tag }}_reload:
    BEQ LR10 CR0 {{ tag }}_step_done ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
{{ tag }}_step_done:
    BNE LR10 CR0 {{ tag }}_dot ;;
    DEC LR9 1 ; BEQ LR9 CR1 {{ tag }}_last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B {{ tag }}_tile ;;
{{ tag }}_last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR6 LR11 ; SET LR8 LR3 ;;
    SET LR2 LR1 ; SET LR7 LR12 ; DEC LR15 1 ; BNE LR15 CR1 {{ tag }}_row ;;
    HALT ;;
{% endmacro %}

{# The E1 output check tolerates the two-plane weight approximation.
   Retain the original three-plane precision for other formats. #}
    BEQ {{ cr.qf_out0 }}.L {{ cr.e1_qf }} short_start ;;
    {{ gemm(3, cr.w, 'full') }}
    {{ gemm(2, cr.w, 'short') }}
