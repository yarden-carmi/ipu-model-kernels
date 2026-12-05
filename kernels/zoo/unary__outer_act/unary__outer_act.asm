{% set chunks = (out0_d1 + 127) // 128 %}
{% macro ee(idx, scalar, acc, qf=cr.qf_in0) %}
    MULT.EE {{ idx }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ qf }}.L ; ACC.{{ acc }}
{% endmacro %}
{% macro product(scalar, acc, idx='LR15', qf=cr.qf_in0) %}
    MULT.RC.VE {{ idx }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ qf }}.L ; ACC.{{ acc }}
{% endmacro %}
{% macro save(act, slot) %}
    ; ACTIVATE.QUANTIZE {{ act }} {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.s0 }} {{ slot }}
{% endmacro %}
{% macro row(ds) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR15 ;;
    {{ product('LR0', 'ADD.FIRST') }} {{ save('identity', 'LR7') }} ; LD.MULT R0 LR0 {{ cr.s0 }} ;;
    {{ product('LR0', 'ADD.FIRST') }} ;;
    {{ ee('LR3', cr.neg_cap, 'MAX') }} {{ save('identity', 'LR6') }} ;;
    {{ product('LR0', 'SUB.FIRST') }} ;;
    {{ ee('LR3', cr.base_cap, 'ADD') }} ;;
    {{ ee('LR3', cr.neg_cap, 'MAX') }} {{ save('identity', 'LR5') }} ; LD.MULT.CYCLIC LR7 {{ cr.s0 }} LR0 ;;
{% for acc, slot in [('ADD.FIRST', 'LR5'), ('SUB.FIRST', 'LR6')] %}
    {{ product('CR1', acc, 'LR0') }} ; LD.MULT.CYCLIC {{ slot }} {{ cr.s0 }} LR10 ;;
    {{ product(cr.neg_inv, 'MAX', 'LR10') }} {{ save('relu', slot) }} {% if loop.last %}; LD.MULT.CYCLIC LR5 {{ cr.s0 }} LR0 {% endif %};;
{% endfor %}
    {{ product(cr.two, 'ADD.FIRST', 'LR0') }} ; LD.MULT.CYCLIC LR6 {{ cr.s0 }} LR10 ;;
    {{ product(cr.two, 'SUB', 'LR10') }} ; LD.MULT R0 LR12 {{ cr.s0 }} ;;
    {{ product('LR0', 'ADD') }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT R0 LR4 {{ cr.s0 }} ;;
    INC LR1 1 ;;
{% endmacro %}
{% macro load_lut(ptr) %}
{% for i in range(5) %}
    LD.LUT {{ i }} CR0 {{ ptr }} ;;
    {% if not loop.last %} INC {{ ptr }} 1 ;; {% endif %}
{% endfor %}
{% endmacro %}
    {{ load_lut('LR8') }}
    INC LR3 128 ; INC LR4 1 ; SET LR8 CR0 ;;
    INC LR5 2 ; INC LR6 3 ; INC LR7 4 ;;
    INC LR8 5 ;;
    {{ ee('LR0', 'CR0', 'ADD.FIRST') }} {{ save('exp2', 'LR8') }} ;;
    ADD LR10 LR3 LR3 ; LD.MULT R1 LR8 {{ cr.s0 }} ;;
    ADD LR15 LR10 LR3 ; INC LR12 6 ; INC LR13 7 ;;
    {{ load_lut('LR2') }}
pixel:
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    {{ ee('LR0', cr.two, 'ADD.FIRST', cr.qf_in1) }} {{ save(act_s0, 'LR4') }} ;;
    {{ ee('LR0', cr.factor, 'ADD.FIRST', cr.qf_in1) }} {{ save(act_s0, 'LR0') }} ;;
    LD.MULT R0 LR0 {{ cr.s0 }} ;;
{% for slot, acc in [('LR12', 'ADD.FIRST'), ('LR13', 'SUB.FIRST')] %}
    {{ ee('LR0', 'CR1', acc) }} ;;
    {{ ee('LR3', cr.zero_threshold, 'SUB') }} {{ save('relu', slot) }} ;;
{% endfor %}
    LD.MULT R0 LR12 {{ cr.s0 }} ;;
    {{ ee('LR0', cr.factor, 'ADD.FIRST') }} ; LD.MULT R0 LR13 {{ cr.s0 }} ;;
    {{ ee('LR0', cr.factor, 'SUB') }} {{ save('identity', 'LR12') }} ; LD.MULT R0 LR4 {{ cr.s0 }} ;;
{% if chunks <= 8 %}
{% for i in range(chunks) %}
    {{ row(cr.full ~ ('.H' if loop.last else '.L')) }}
{% endfor %}
{% else %}
    SET LR11 LR1 ;;
    INC LR11 {{ chunks - 1 }} ;;
channel:
    {{ row(cr.full ~ '.L') }}
    BLT.S LR1 LR11 channel ;;
    {{ row(cr.full ~ '.H') }}
{% endif %}
    INC LR9 1 ;;
    BLT.S LR9 LR14 pixel ;;
    HALT ;;
