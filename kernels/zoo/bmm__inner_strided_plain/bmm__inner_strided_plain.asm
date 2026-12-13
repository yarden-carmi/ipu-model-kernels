{# A is read in its producer's layout. Broadcast the selected head feature
   over one RHS token tile; add the bias directly into the live accumulator. #}
{% macro mac(first) -%}
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro finish(half, branch='') %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.dsfull }}.{{ half }} {{ cr.qf_bias }}.L ; ACC.ADD ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {{ branch }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
head:
    SET LR7 LR1 ; SET LR8 CR0 ;;
row:
    SET LR10 CR0 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
tile:
    ADD LR9 LR3 LR10 ; SET LR15 LR2 ; SET LR12 {{ cr.s0_k }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
{% if 128 % s0_k == 0 and s0_k > 2 %}
    {{ mac(true) }} LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 2 ;;
reduce:
    {{ mac(false) }} LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.tiles }} ; INC LR15 1 ; DEC LR12 1 ; BNE LR12 CR1 reduce ;;
    {{ mac(false) }} LD.MULT R0 LR4 {{ cr.bias }} ; INC LR10 1 ; INC LR15 1 ;;
{% else %}
    SET LR11 LR7 ;;
    {% macro step(first) %}
    {{ mac(first) }} DEC LR12 1 ; BEQ LR12 CR1 bias ;;
    INC.MODP2 LR15 CR1 7 ;;
    BNE LR15 CR0 next_feature ;;
    INC LR11 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
    {% endmacro %}
    {{ step(true) }}
next_feature:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.tiles }} ;;
    {{ step(false) }}
    B next_feature ;;
bias:
    LD.MULT R0 LR4 {{ cr.bias }} ; INC LR10 1 ;;
{% endif %}
{% if s0_n % 128 == 0 %}
    {{ finish('L', '; BLT.S LR10 ' ~ cr.tiles ~ ' more_tiles') }}
{% else %}
    BLT.S LR10 {{ cr.tiles }} full ;;
    {{ finish('H') }}
{% endif %}
    ADD LR7 LR7 {{ cr.arows }} ; INC LR8 1 ; INC LR4 1 ;;
    BLT.S LR8 {{ cr.headinfo }}.L row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.s0_b }} done ;;
    ADD LR3 LR3 LR13 ; ADD LR2 LR2 {{ cr.s0_k }} ; SET LR9 CR0 ;;
    INC LR9 128 ;;
normalize:
    BLT.S LR2 LR9 normalized ;;
    SUB LR2 LR2 LR9 ; INC LR1 1 ; B normalize ;;
normalized:
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.headinfo }}.H head ;;
    SET LR6 CR0 ; SET LR2 CR0 ; ADD LR1 LR1 LR14 ; B head ;;
{% if s0_n % 128 != 0 %}
full:
    {{ finish('L') }}
{% endif %}
more_tiles:
    LD.MULT R0 LR7 {{ cr.in0 }} ; INC LR4 1 ; B tile ;;
done:
    HALT ;;
