{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro number(reg, n) %}
{% if n > 255 %}
    {{ number(reg, n // 2) }}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
    {% if n % 2 %}INC {{ reg }} 1 ;;{% endif %}
{% else %}
    SET {{ reg }} CR0 ;;
    INC {{ reg }} {{ n }} ;;
{% endif %}
{% endmacro %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro scatter(advance=false, prefetch=false) %}
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7
    {% if advance %}; ADDBI LRD12 1{% endif %}
    {% if prefetch %}; ADD LR4 LR4 {{ cr.ic }} ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %}
{% endmacro %}
{% macro tile(n, last_tile) %}
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR8 CR1 ;;
    {{ number('LR9', (in0_d2 - 1) % 128 + 1 if last_tile else 128) }}
    LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ LR9 CR1 singleton_{{ n }} ;;
    {{ scatter(prefetch=true) }} ; INC LR8 2 ;;
    BLT.S LR9 LR8 finish_{{ n }} ;;
gather_next_{{ n }}:
    {{ scatter(advance=true, prefetch=true) }} ; INC LR8 1 ; BLT.S LR8 LR9 gather_next_{{ n }} ;;
finish_{{ n }}:
    {{ scatter(advance=true) }} ; B gathered_{{ n }} ;;
singleton_{{ n }}:
    {{ scatter() }} ;;
gathered_{{ n }}:
    ADD LR4 LR4 {{ cr.ic }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail if last_tile else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endmacro %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR0 ;;
    SET LR0 CR0 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    {% if in0_d2 == 197 %}
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_neg, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    {% endif %}
    LD.MULT.CYCLIC LR14 {{ cr.scalar }} LR14 ;;
    SET LR3 CR0 ; SET LR15 CR0 ; SET LR10 CR0 ;;
batch:
    SET LR2 CR0 ; SET LR5 LR10 ; SET LR11 CR0 ;;
column:
    SET LR6 CR0 ; SET LR1 LR5 ;;
channel:
    SET LR4 LR1 ;;
    {% if (in0_d2 + 127) // 128 <= 32 %}
    {% for t in range((in0_d2 + 127) // 128) %}
    {{ tile(t, t == (in0_d2 + 127) // 128 - 1) }}
    {% endfor %}
    {% else %}
    SET LR7 CR0 ;;
tile:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR8 CR1 ;;
    INC LR7 1 ;;
    {{ number('LR9', (in0_d2 + 127) // 128) }}
    BNE LR7 LR9 full_tile ;;
    {{ number('LR9', (in0_d2 - 1) % 128 + 1) }}
    B gather ;;
full_tile:
    SET LR9 CR0 ;;
    INC LR9 128 ;;
gather:
    LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ LR9 CR1 singleton ;;
    {{ scatter(prefetch=true) }} ; INC LR8 2 ;;
    BLT.S LR9 LR8 finish ;;
gather_next:
    {{ scatter(advance=true, prefetch=true) }} ; INC LR8 1 ; BLT.S LR8 LR9 gather_next ;;
finish:
    {{ scatter(advance=true) }} ; B gathered ;;
singleton:
    {{ scatter() }} ;;
gathered:
    ADD LR4 LR4 {{ cr.ic }} ;;
    {{ number('LR9', (in0_d2 + 127) // 128) }}
    BEQ LR7 LR9 tail_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B tile ;;
tail_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    {% endif %}
    ADD LR1 LR1 {{ cr.plane }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.channels }} channel ;;
    INC LR2 1 ; INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 same_chunk ;;
    INC LR5 1 ;;
same_chunk:
    BLT.S LR2 {{ cr.width }} column ;;
    SET LR10 LR1 ; INC LR15 1 ;;
    {{ number('LR9', in0_d0) }}
    BLT.S LR15 LR9 batch ;;
    HALT ;;
