{% set f = cr.sizes ~ '.L' %}
{% set kt = cr.sizes ~ '.H' %}
{% set chunks = (s0_k + 127) // 128 %}
{% set cache = ['LR12', 'LR15', 'LR11'][:[3, chunks] | min] %}
{% macro dot(acc, ds, slot='LR0') -%}
MULT.RC.VV {{ slot }} R0 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ acc }} LR2 {{ ds }}
{%- endmacro %}
{% macro add(q) -%}
MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }}.L ; ACC.ADD
{%- endmacro %}
{% macro store(ds) %}
    LD.MULT R0 LR1 {{ cr.bias }} ; SET LR2 CR0 ;;
    {{ add(cr.qf_bias) }} ; LD.MULT R1 LR1 {{ cr.in1 }} ;;
    MULT.VE LR12 CR1 0 LR0 {{ f }} {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.addend }} ;;
    {{ add(cr.qf_addend) }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR12 CR0 ;;
    DEC LR4 1 ; INC LR12 128 ;;
    ADD LR15 LR12 LR12 ;;
    ADD LR11 LR15 LR12 ;;
pair:
    SET LR10 CR0 ;;
channel:
    SET LR5 CR0 ; SET LR3 LR13 ; SET LR7 LR4 ;;
{% for slot in cache %}
    LD.MULT.CYCLIC LR7 {{ cr.weight }} {{ slot }} ; INC LR7 1 ;;
{% endfor %}
    DEC LR5 1 ;;
token:
    SET LR7 LR4 ; SET LR6 LR5 ; SET LR8 {{ cr.chunks }} ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR6 1 ; DEC LR8 {{ cache | length }} ; INC LR7 {{ cache | length }} ;;
{% for slot in cache %}
    {{ dot('.FIRST' if loop.first else '', kt if loop.index == chunks else f, slot) }}{% if not loop.last %} ; LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR6 1{% elif chunks > cache | length %} ; LD.MULT R0 LR7 {{ cr.weight }} ; INC LR7 1{% endif %} ;;
{% endfor %}
{% if 3 < chunks <= 32 %}
{% for i in range(3, chunks) %}
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; INC LR6 1 ;;
    {{ dot('', kt if loop.last else f) }}{% if not loop.last %} ; LD.MULT R0 LR7 {{ cr.weight }} ; INC LR7 1{% endif %} ;;
{% endfor %}
{% elif chunks > 32 %}
chunk:
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; INC LR6 1 ; BEQ LR8 CR1 last_chunk ;;
    {{ dot('', f) }} ; LD.MULT R0 LR7 {{ cr.weight }} ; INC LR7 1 ; DEC LR8 1 ; B chunk ;;
last_chunk:
    {{ dot('', kt) }} ;;
{% endif %}
    ADD LR5 LR5 {{ cr.chunks }} ; DEC LR3 1 ; INC LR2 1 ; BEQ LR3 CR1 channel_end ;;
    BLT.S LR2 LR12 token ;;
    {{ store(f) }}
    B token ;;
channel_end:
    ADD LR4 LR4 {{ cr.chunks }} ; DEC LR9 1 ; BEQ LR9 CR1 final ;;
    BNE LR10 CR0 pair_end ;;
    INC LR10 1 ; BLT.S LR2 LR12 channel ;;
    {{ store(f) }}
    B channel ;;
pair_end:
    {{ store(cr.tails ~ '.L') }}
    B pair ;;
final:
    {% if s0_n % 2 and (s0_m % 128) != 0 %}
    {{ store(cr.tails ~ '.H') }}
    {% else %}
    {{ store(cr.tails ~ '.L' if s0_n % 2 == 0 else f) }}
    {% endif %}
{% if s0_n % 2 and ((2 * s0_m - 1) // 128 > (s0_m - 1) // 128) %}
    SET LR11 {{ lr.pad_end }} ;;
    DEC LR1 1 ;;
zero_padding:
    MULT.VE LR0 CR0 0 LR0 {{ f }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; BLT.S LR1 LR11 zero_padding ;;
{% endif %}
    HALT ;;
