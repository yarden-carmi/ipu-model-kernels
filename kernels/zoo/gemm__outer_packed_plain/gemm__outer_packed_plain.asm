{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.body ~ '.L' %}
{% set resident = k <= 256 %}
{# The original bias-seeded broadcast MAC now broadcasts a weight instead
   of an activation. Each lane computes its own pixel for this channel. #}
{% macro multiply(next='', branch='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR3 1{% if next %} ; {{next}}{% endif %}{{branch}} ;;
{% endmacro %}
{% macro chunk(count, label, second=false) %}
{% if resident %}
    SET LR3 {{'LR12' if second else cr.minusone}} ; {{load()}} ;;
{% else %}
    LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ; SET LR3 {{cr.minusone}} ;;
    {{ load() }} ;;
{% endif %}
{% if count > 1 %}
    SET LR10 {{'LR12' if second else cr.minusone}} ;; INC LR10 {{count - 2}} ;;
{{label}}_lane:
    {{ multiply(load(), ' ; BLT.S LR3 LR10 ' ~ label ~ '_lane') }}
{% endif %}
    {{ multiply() }}
{% endmacro %}
{% macro load() %}LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ; ADD LR2 LR2 {{cr.width}}{% endmacro %}
{% macro number(r,n) %}
    SET {{r}} CR0 ;;
{% for bit in range(n.bit_length()-1,-1,-1) %}
{% if not loop.first %}    ADD {{r}} {{r}} {{r}} ;; {% endif %}
{% if (n // 2**bit) % 2 %}    INC {{r}} 1 ;; {% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 {{cr.minusone}} ; SET LR6 {{cr.minusone}} ;; SET LR13 {{cr.n}} ;;
{% if resident %}
    SET LR11 CR0 ;; INC LR11 128 ;;
    SET LR12 {{cr.minusone}} ;; INC LR12 128 ;;
{% endif %}
channel:
    SET LR8 CR0 ; SET LR9 {{cr.width}} ;;
{% if resident %}
    SET LR4 LR6 ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR11 ; INC LR4 1 ;;
    LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ;;
{% if k > 128 %}
    LD.MULT R1 LR4 {{cr.w}} ; INC LR4 1 ;;
{% endif %}
{% endif %}
tile:
{% if resident %}
    SUB LR2 LR8 {{cr.width}} ;;
    MULT.RC.VE LR11 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ;;
    {{chunk([k, 128] | min, 'full')}}
{% if k > 128 %}
    {{chunk(k - 128, 'tail', true)}}
{% endif %}
{% else %}
    SET LR4 LR6 ; SUB LR2 LR8 {{cr.width}} ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ;;
{% if k >= 128 %}
    {{number('LR7', k // 128)}}
full_chunk:
    {{chunk(128, 'full')}}
    DEC LR7 1 ; BNE LR7 CR1 full_chunk ;;
{% endif %}
{% if k % 128 %}
    {{chunk(k % 128, 'tail')}}
{% endif %}
{% endif %}
    DEC LR9 1 ; BEQ LR9 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{oq}} {{cr.out0}} LR5 ; INC LR5 1 ;;
    INC LR8 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{oq}} {{cr.out0}} LR5 ; INC LR5 1 ;;
    SET LR6 LR4 ; DEC LR13 1 ; BNE LR13 CR1 channel ;;
    HALT ;;
