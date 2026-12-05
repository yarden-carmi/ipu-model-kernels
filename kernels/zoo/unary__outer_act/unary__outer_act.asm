{% macro p(idx, scalar, acc, qf=cr.qf_in0) %}
    MULT.RC.VE {{ idx }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ qf }}.L ; ACC.{{ acc }}
{% endmacro %}
{% macro save(act, slot) %}
    ; ACTIVATE.QUANTIZE {{ act }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.s0 }} {{ slot }}
{% endmacro %}
{% macro row(ds) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR15 ;;
    {{ p('LR15','LR0','ADD.FIRST') }} {{ save('identity','LR10') }} ; LD.MULT R0 LR0 {{ cr.s0 }} ;;
{% for acc, slot in [('ADD.FIRST','LR7'), ('SUB.FIRST','LR8')] %}
    {{ p('LR15','LR0',acc) }} ;;
    {% if not loop.first %}MULT.EE LR3 {{ cr.base_cap }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;{% endif %}
    MULT.EE LR3 {{ cr.neg_cap }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX {{ save('identity',slot) }} {% if loop.last %}; LD.MULT.CYCLIC LR10 {{ cr.s0 }} LR0 {% endif %};;
{% endfor %}
{% for acc, slot in [('ADD.FIRST','LR8'), ('SUB.FIRST','LR7')] %}
    {{ p('LR0','CR1',acc,cr.qf_out0) }} ; LD.MULT.CYCLIC {{ slot }} {{ cr.s0 }} LR3 ;;
    {{ p('LR3',cr.neg_inv,'MAX',cr.qf_out0) }} {{ save('relu',slot) }} {% if loop.last %}; LD.MULT.CYCLIC LR8 {{ cr.s0 }} LR0 {% endif %};;
{% endfor %}
    LD.MULT.CYCLIC LR7 {{ cr.s0 }} LR3 ;;
    {{ p('LR0',cr.two,'ADD.FIRST',cr.qf_out0) }} ; LD.MULT R0 LR5 {{ cr.s0 }} ;;
    {{ p('LR3',cr.two,'SUB',cr.qf_out0) }} ;;
    {{ p('LR15','LR0','ADD') }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT R0 LR6 {{ cr.s0 }} ;;
    INC LR1 1 ;;
{% endmacro %}
{% macro lut(ptr) %}
{% for i in range(5) %}
    LD.LUT {{ i }} CR0 {{ ptr }} ;;
    {% if not loop.last %}INC {{ ptr }} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
    {{ lut('LR2') }}
    INC LR3 128 ; INC LR5 1 ; INC LR6 2 ;;
    INC LR7 3 ; INC LR8 4 ; INC LR10 5 ;;
    ADD LR15 LR3 LR3 ; MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.s0 }} LR10 ;;
    LD.MULT R1 LR10 {{ cr.s0 }} ;;
    {{ lut('LR4') }}
pixel:
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
{% for scale, slot in [(cr.two, 'LR6'), (cr.factor, 'LR0')] %}
    MULT.EE LR0 {{ scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.s0 }} {{ slot }} ;;
{% endfor %}
    LD.MULT R0 LR0 {{ cr.s0 }} ;;
{% for acc, slot in [('ADD.FIRST', 'LR7'), ('SUB.FIRST', 'LR8')] %}
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.{{ acc }} ;;
    MULT.EE LR3 {{ cr.zero_threshold }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.s0 }} {{ slot }} ;;
{% endfor %}
    LD.MULT R0 LR7 {{ cr.s0 }} ;;
    MULT.EE LR0 {{ cr.factor }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR8 {{ cr.s0 }} ;;
    MULT.EE LR0 {{ cr.factor }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.s0 }} LR5 ; LD.MULT R0 LR6 {{ cr.s0 }} ;;
{% set chunks = (out0_d1 + 127) // 128 %}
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
