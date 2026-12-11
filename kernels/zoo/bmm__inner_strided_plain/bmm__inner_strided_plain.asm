{% set full = cr.widths ~ '.L' %}
{% set tail = cr.widths ~ '.H' %}
{% set work = cr.work ~ '.L' %}
{% set unsigned = cr.work ~ '.H' %}
{% macro lut(base) %}
    SET LR12 {{ base }} ;;
    DEC LR12 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} CR0 LR12 ; INC LR12 1 ;;
{% endfor %}
{% endmacro %}
{# Split an accumulator tile into a leading term and three residuals. #}
{% macro spill(ds, ptr) %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} {{ ptr }} ;;
{% for i in range(3) %}
    LD.MULT R1 {{ ptr }} {{ cr.tmp }} ;;
    MULT.VE LR13 CR1 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ; ADD {{ ptr }} {{ ptr }} {{ cr.steps }}.H ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} {{ ptr }} ;;
{% endfor %}
{% endmacro %}
{% macro dot(ds, tag) %}
    ADD LR9 LR8 LR3 ; SET LR10 LR2 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR13 LR2 {{ cr.steps }}.L ; DEC LR10 1 ;;
    DEC LR13 3 ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.steps }}.H ; INC LR10 1 ;;
{{ tag }}_feature:
    MULT.RC.VE LR0 LR10 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.steps }}.H ; INC LR10 1 ; BLT.S LR10 LR13 {{ tag }}_feature ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR10 1 ; SET LR13 CR0 ; SET LR12 LR8 ;;
    INC LR13 128 ;;
    {{ spill(ds,'LR12') }}
{% endmacro %}
{% macro pass(tag, body) %}
    SET LR8 CR0 ; SET LR11 {{ cr.steps }}.H ;;
    DEC LR11 1 ;;
    BEQ LR8 LR11 {{ tag }}_tail ;;
{{ tag }}_tile:
    {{ body(full, tag ~ '_full') }}
    INC LR8 1 ;;
    BLT.S LR8 LR11 {{ tag }}_tile ;;
{{ tag }}_tail:
    {{ body(tail, tag ~ '_last') }}
{% endmacro %}
{% macro maximum(ds,tag) %}
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ work }} ; AGG.MAX LR0 {{ ds }} ;;
{% endmacro %}
{% macro reconstruct(ds,scale) %}
    SET LR9 LR8 ; LD.MULT R1 LR8 {{ cr.tmp }} ;;
    MULT.VE LR13 {{ scale }} 0 LR0 {{ ds }} {{ work }} ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ cr.steps }}.H ; LD.MULT R1 LR9 {{ cr.tmp }} ;;
    MULT.EE LR0 {{ scale }} 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
{% for i in range(3) %}
    MULT.VE LR13 {{ scale }} 0 LR0 {{ ds }} {{ work }} ; ACC.ADD {% if not loop.last %}; ADD LR9 LR9 {{ cr.steps }}.H ; LD.MULT R1 LR9 {{ cr.tmp }} {% else %}; ADD LR9 LR10 CR1 ; LD.MULT R1 LR9 {{ cr.tmp }} {% endif %};;
{% endfor %}
{% endmacro %}
{% macro center(ds,tag) %}
    {{ reconstruct(ds,'CR1') }}
    MULT.EE LR13 {{ cr.floor }} 0 LR0 {{ ds }} {{ work }} ; ACC.MAX ; SET LR9 LR8 ;;
    {{ spill(ds,'LR9') }}
{% endmacro %}
{% macro exponent(ds,tag) %}
    {{ reconstruct(ds,cr.log2e) }}
    MULT.EE LR13 CR1 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE exp2 {{ ds }} {{ unsigned }} {{ cr.tmp }} LR8 ;;
{% endmacro %}
{% macro sum(ds,tag) %}
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ unsigned }} ; AGG.SUM LR0 {{ ds }} ;;
{% endmacro %}
{% macro output(ds,tag) %}
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ unsigned }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ unsigned }} {{ cr.tmp }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ unsigned }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 {{ cr.sizes }}.H ;;
head:
    SET LR6 {{ cr.sizes }}.L ;;
row:
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    {{ pass('logits',dot) }}
    BNE LR6 CR1 keep_rhs ;;
    SET LR3 LR9 ;;
    INC LR3 1 ;;
keep_rhs:
    SET LR10 {{ cr.steps }}.H ; SET LR12 CR0 ;;
    ADD LR10 LR10 LR10 ;;
    ADD LR10 LR10 LR10 ;;
    {{ lut('LR14') }}
    SET LR9 LR10 ;;
    INC LR9 1 ; MULT.VE LR0 CR0 0 LR0 {{ full }} {{ work }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ work }} {{ cr.tmp }} LR9 ;;
    SET LR12 CR0 ;;
    INC LR12 18 ;;
refine:
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ work }} ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full if s0_n > 128 else tail }} {{ work }} ; AGG.MAX.FIRST LR0 {{ full if s0_n > 128 else tail }} ;;
    {{ pass('max',maximum) }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.tmp }} ;;
    MULT.EE LR0 {{ cr.shift_lo }} 0 LR0 {{ full }} {{ work }} ; ACC.ADD.FIRST ; BEQ LR12 CR0 final_shift ;;
    MULT.EE LR0 {{ cr.shift_hi }} 0 LR0 {{ full }} {{ work }} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.tmp }} ;;
    {{ pass('center',center) }}
    DEC LR12 1 ;;
    B refine ;;
final_shift:
    MULT.EE LR0 {{ cr.shift_hi }} 0 LR0 {{ full }} {{ work }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.tmp }} ;;
    {{ lut('LR14') }}
    {{ pass('exp',exponent) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ unsigned }} ; ACC.ADD.FIRST ;;
    {{ pass('total',sum) }}
    {{ lut('LR15') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.tmp }} ;;
    SET LR9 LR10 ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ work }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ unsigned }} {{ cr.tmp }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.tmp }} ;;
    {{ pass('write',output) }}
    INC.MODP2 LR2 {{ cr.steps }}.L 7 ; DEC LR6 1 ;;
    BNE LR2 CR0 query_next ;;
    INC LR7 1 ;;
query_next:
    BNE LR6 CR0 row ;;
    DEC LR5 1 ;;
    BNE LR5 CR0 head ;;
    HALT ;;
