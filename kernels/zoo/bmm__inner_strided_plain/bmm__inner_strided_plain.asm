{# As in the seed, broadcast one operand and accumulate a vector of
   independent outputs. Here the query feature is the scalar, since the
   handed key tensor has tokens along the lanes. #}
{% set arows = (in0_d2 + 127) // 128 %}
{% set btiles = (in1_d1 + 127) // 128 %}
{% set aligned = k <= 128 and 128 % k == 0 %}
{% macro mac(first) -%}
    MULT.RC.VE LR14 LR11 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro load_b() -%}
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;
{%- endmacro %}
{% macro offset(reg, amount) %}
{% set value = amount | abs %}
{% if value > 0 and value < 256 %}
    {{ 'INC' if amount > 0 else 'DEC' }} {{ reg }} {{ value }} ;;
{% elif value > 0 %}
    SET LR12 CR0 ;;
{% for bit in range(31, -1, -1) if value // (2 ** bit) > 0 %}
    ADD LR12 LR12 LR12 ;;
    {% if (value // (2 ** bit)) % 2 %} INC LR12 1 ;; {% endif %}
{% endfor %}
    {{ 'ADD' if amount > 0 else 'SUB' }} {{ reg }} {{ reg }} LR12 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
head:
    SET LR6 LR1 ; SET LR7 CR0 ;;
row:
    SET LR9 CR0 ; SET LR14 CR0 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
tile:
    ADD LR10 LR3 LR9 ; SET LR11 LR2 ; SET LR13 {{ cr.reduce_count }} ; {{ load_b() }} ;;
{% if k == 1 %}
    {{ mac(true) }} ;;
{% elif aligned %}
    {{ mac(true) }} ADD LR10 LR10 {{ cr.btiles }} ; {{ load_b() }} ;;
{% if k > 2 %}
reduce:
    {{ mac(false) }} ADD LR10 LR10 {{ cr.btiles }} ; INC LR11 1 ; DEC LR13 1 ; {{ load_b() }} BGT.S LR13 CR1 reduce ;;
{% endif %}
    {{ mac(false) }} INC LR11 1 ;;
{% else %}
    SET LR12 LR6 ;;
    {{ mac(true) }} DEC LR13 1 ; B advance ;;
reduce:
    {{ mac(false) }} DEC LR13 1 ;;
advance:
    BEQ LR13 CR0 store ; INC.MODP2 LR11 CR1 7 ;;
    ADD LR10 LR10 {{ cr.btiles }} ; {{ load_b() }} BNE LR11 CR0 reduce ;;
    INC LR12 1 ; LD.MULT R0 LR12 {{ cr.in0 }} ; B reduce ;;
{% endif %}
store:
    BLT.S LR9 {{ cr.last_tile }} full ;;
{% if (n - 1) % 128 >= 64 %}
    BEQ LR14 CR0 full ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; ADD LR6 LR6 {{ cr.arows }} ; INC LR7 1 ;;
    INC LR8 1 ; BLT.S LR7 {{ cr.m }} row ;;
    INC LR4 1 ; INC LR5 1 ;;
    BEQ LR4 {{ cr.b }} done ;;
    {{ offset('LR3', k * btiles) }}
    {{ offset('LR2', k) }}
normalize:
    BLT.S LR2 LR15 normalized ;;
    SUB LR2 LR2 LR15 ; INC LR1 1 ; B normalize ;;
normalized:
    BLT.S LR5 {{ cr.out0_d1 }} head ;;
    SET LR5 CR0 ; SET LR2 CR0 ;;
    {{ offset('LR1', in0_d1 * arows - (out0_d1 * k // 128)) }}
    {{ offset('LR3', (in1_d2 - out0_d1 * k) * btiles) }}
    B head ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ; {% if not aligned and k > 1 %} LD.MULT R0 LR6 {{ cr.in0 }} ; {% endif %} BNE LR14 CR0 upper_done ;;
    INC LR14 64 ; B tile ;;
upper_done:
    SET LR14 CR0 ; INC LR9 1 ; B tile ;;
done:
    HALT ;;
