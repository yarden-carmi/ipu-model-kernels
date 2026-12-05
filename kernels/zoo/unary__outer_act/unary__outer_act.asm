{% macro reciprocal(scale, slot, load='') %}
    MULT.EE LR0 {{ scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.s0 }} {{ slot }} {{ load }} ;;
{% endmacro %}
{% macro product(scalar, acc, qf=cr.qf_in0, index='LR15') %}
    MULT.RC.VE {{ index }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ qf }}.L ; ACC.{{ acc }}
{% endmacro %}
{% macro save(act, slot) %}
    ; ACTIVATE.QUANTIZE {{ act }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.s0 }} {{ slot }}
{% endmacro %}
{% macro boost(acc, slot, cap=false) %}
    {{ product('LR0', acc) }} ;;
    {% if cap %} MULT.EE LR3 {{ cr.base_cap }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;; {% endif %}
    MULT.EE LR3 {{ cr.neg_cap }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX {{ save('identity', slot) }} ;;
{% endmacro %}
{% macro merge(acc, slot) %}
    {{ product('CR1', acc, cr.qf_out0, 'LR0') }} ; LD.MULT.CYCLIC {{ slot }} {{ cr.s0 }} LR10 ;;
    {{ product(cr.neg_inv, 'MAX', cr.qf_out0, 'LR10') }} {{ save('relu', slot) }} ;;
{% endmacro %}
{% macro load_lut(ptr) %}
{% for i in range(5) %}
    LD.LUT {{ i }} CR0 {{ ptr }} ;;
{% if not loop.last %}    INC {{ ptr }} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR12 CR0 ; SET LR13 CR0 ;;
    {{ load_lut('LR2') }}
    INC LR3 128 ; INC LR4 1 ; INC LR8 5 ;;
    INC LR5 2 ; INC LR6 3 ; INC LR7 4 ; MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.s0 }} LR8 ;;
    ADD LR10 LR3 LR3 ; LD.MULT R1 LR8 {{ cr.s0 }} ;;
    ADD LR15 LR10 LR3 ; INC LR12 6 ; INC LR13 7 ;;
    {{ load_lut('LR11') }}

{% macro row(ds, last=false) %}
    {{ product('LR0', 'ADD.FIRST') }} {{ save('identity', 'LR7') }} ; LD.MULT R0 LR0 {{ cr.s0 }} ;;
    {{ boost('ADD.FIRST', 'LR6') }}
    {{ boost('SUB.FIRST', 'LR5', true) }}
    LD.MULT.CYCLIC LR7 {{ cr.s0 }} LR0 ;;
    {{ merge('ADD.FIRST', 'LR5') }}
    {{ merge('SUB.FIRST', 'LR6') }}
    LD.MULT.CYCLIC LR5 {{ cr.s0 }} LR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.s0 }} LR10 ;;
    {{ product(cr.two, 'ADD.FIRST', cr.qf_out0, 'LR0') }} ; LD.MULT R0 LR12 {{ cr.s0 }} ;;
    {{ product(cr.two, 'SUB', cr.qf_out0, 'LR10') }} ;;
    {{ product('LR0', 'ADD') }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 {% if not last %}; LD.MULT R0 LR4 {{ cr.s0 }}{% endif %} ;;
    INC LR1 1 ; {% if last %}BLT.S LR9 LR14 pixel{% else %}LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR15{% endif %} ;;
{% endmacro %}

pixel:
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    {{ reciprocal(cr.two, 'LR4', '; LD.MULT.CYCLIC LR1 ' ~ cr.in0 ~ ' LR15') }}
    {{ reciprocal(cr.factor, 'LR0', '; INC LR9 1') }}
    {# Only exact zeros can leave the boosted reciprocal above the threshold.
       Restore IEEE infinity for those zeros without altering finite NX8 quotients. #}
    LD.MULT R0 LR0 {{ cr.s0 }} ;;
{% for slot, acc in [('LR12', 'ADD.FIRST'), ('LR13', 'SUB.FIRST')] %}
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.{{ acc }} ;;
    MULT.EE LR3 {{ cr.zero_threshold }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.s0 }} {{ slot }} ;;
{% endfor %}
    LD.MULT R0 LR12 {{ cr.s0 }} ;;
    MULT.EE LR0 {{ cr.factor }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR13 {{ cr.s0 }} ;;
    MULT.EE LR0 {{ cr.factor }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.s0 }} LR12 ; LD.MULT R0 LR4 {{ cr.s0 }} ;;
{% set chunks = (out0_d1 + 127) // 128 %}
{% if chunks <= 8 %}
{% for i in range(chunks) %}
    {{ row(cr.full ~ ('.H' if loop.last else '.L'), loop.last) }}
{% endfor %}
{% else %}
    SET LR11 LR1 ;;
    INC LR11 {{ chunks - 1 }} ;;
channel:
    {{ row(cr.full ~ '.L') }}
    BLT.S LR1 LR11 channel ;;
    {{ row(cr.full ~ '.H', true) }}
{% endif %}
    HALT ;;
