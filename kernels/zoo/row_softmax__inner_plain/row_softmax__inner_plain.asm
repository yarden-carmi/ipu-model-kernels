{# Read each handed lane-3 row in place. #}
{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.scratch_qf ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set chunks = (n+127)//128 %}
{% set act = act_out0 | default('identity') %}
{% macro lut(table) %}
    DEC LR5 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR5 ; INC LR5 1 ;;
{% endfor %}
    SET LR5 CR0 ;;
{% endmacro %}
{% macro power(delta,slot) %}
{% for i in range(delta) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} {{ slot }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro coefficient(base,unit,count) %}
    LD.MULT R0 {{ base }} {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 {{ unit }} {{ cr.tmp }} ;;
{% for i in range(count) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} {{ unit }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro num(reg,v) %}
    SET {{ reg }} CR0 ;;
{% for s in [28,21,14,7,0] %}
{% if v//(2**(s+7)) %}{% for bit in range(7) %}    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}{% endif %}
{% if (v//(2**s))%128 %}    INC {{ reg }} {{ (v//(2**s))%128 }} ;;
{% endif %}{% endfor %}
{% endmacro %}
{# First and tail chunks get their own masks; only the interior can loop. #}
{% macro scan(tag) %}
{% if chunks <= 32 %}
{% for i in range(chunks) %}{{ caller(tail if loop.last else full, loop.first, loop.last, '') }}{% endfor %}
{% else %}
{{ caller(full, true, false, '') }}
{{ num('LR10',chunks-2) }}
{{ tag }}_middle:
{{ caller(full, false, false, ' ; DEC LR10 1 ; BNE LR10 CR1 ' ~ tag ~ '_middle') }}
{{ caller(tail, false, true, '') }}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR14 CR0 ; SET LR7 CR1 ; INC LR6 5 ;;
    INC LR14 6 ;;
{{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
{{ power(1,'LR7') }}
{{ power(4,'LR6') }}
{{ power(4,'LR0') }}
{{ power(4,'LR14') }}
{{ coefficient('LR7','LR6',7) }}
{{ coefficient('LR0','LR14',4) }}
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ; SET LR13 CR0 ;;
    INC LR13 128 ; LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR13 ; SET LR2 CR0 ;;
    SET LR6 CR0 ;;
    INC LR6 128 ;;
    INC LR6 128 ; SET LR1 CR1 ;;
    SET LR11 LR6 ;;
    SET LR7 CR0 ; DEC LR2 1 ;;
    DEC LR7 1 ;;
    SET LR12 CR0 ;;
    INC LR12 5 ;;
{% if in0_d2 == 1 and n >= 128 %}
    SET LR15 CR0 ;;
    DEC LR15 1 ;;
{% endif %}
{% if chunks == 1 %}
    SET LR4 LR2 ;;
{% endif %}
row:
{% if chunks == 1 %}
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.staged }} LR6 ; DEC LR5 1 ;;
{% else %}
    ADD LR4 LR2 CR1 ; LD.MULT.CYCLIC LR4 {{ cr.staged }} LR6 ;;
{% endif %}
{% call(ds,first,last,step) scan('max') %}
    MULT.RC.VE LR11 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX{% if first %}.FIRST{% endif %} LR0 {{ ds }}{% if last %} ; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR1{% if chunks == 1 %} ; LD.MULT R0 LR12 {{ cr.tmp }}{% endif %}{% else %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.staged }} LR6{% endif %}{{ step }} ;;
{% endcall %}
{% if chunks > 1 %}
{{ lut(cr.lut_exp2) }}
    LD.MULT R1 LR1 {{ cr.tmp }} ; SET LR4 LR2 ; SET LR3 CR0 ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.staged }} LR6 ; DEC LR3 1 ;;
{% else %}
    LD.LUT 0 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
{% endif %}
{% call(ds,first,last,step) scan('exp') %}
{% if chunks > 1 %}
    LD.MULT R0 LR12 {{ cr.tmp }} ;;
{% endif %}
    MULT.RC.VV LR11 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; INC LR12 1 ; LD.MULT R0 LR12 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; DEC LR12 1 {% if chunks == 1 %}; LD.LUT 1 {{ cr.lut_exp2 }} LR5 ; INC LR5 1{% endif %} ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD {% if chunks == 1 %}; LD.LUT 2 {{ cr.lut_exp2 }} LR5 ; INC LR5 1{% endif %} ;;
{% if chunks == 1 %}
    LD.LUT 3 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ; SET LR3 CR0 ;;
{% endif %}
    MULT.RC.VE LR13 LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR3 {% if chunks > 1 %}; INC LR3 1{% endif %}{% if not last %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.staged }} LR6{% endif %}{% if not step %} ;;
{% else %} ;;
    DEC LR10 1 ; BNE LR10 CR1 exp_middle ;;
{% endif %}
{% endcall %}
{% if chunks == 1 %}    SET LR5 CR0 ;;{% endif %}
{{ lut(cr.lut_reciprocal) }}
    SET LR3 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.roots }} LR6 ;;
{% call(ds,first,last,step) scan('sum') %}
    MULT.RC.VS LR6 0 LR0 {{ ds }} {{ root }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }}{% if last %} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ root }} {{ cr.tmp }} LR0{% else %} ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR6{% endif %}{{ step }} ;;
{% endcall %}
    SET LR3 CR0 ; LD.MULT R1 LR0 {{ cr.tmp }} ;;
{% if chunks > 1 %}    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR6 ;;
{% endif %}
{% call(ds,first,last,step) scan('norm') %}
    MULT.RC.VE LR6 LR13 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR6 R0 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {% if n == 16 %}{{ cr.packed_stage }}{% else %}{{ cr.out0 }}{% endif %} {% if in0_d2 == 1 and n >= 128 %}LR15 ; INC LR15 1 ; INC LR7 1{% else %}LR7 ; INC LR7 1{% endif %}{% if not last %} ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR6{% endif %}{{ step }} ;;
{% endcall %}
{% if in0_d2 == 1 and n >= 128 %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ;;
{{ num('LR9',15 * chunks - 1) }}
pad_output:
    ACTIVATE.QUANTIZE identity {{ cr.zero_ds }}.L {{ qo }} {{ cr.out0 }} LR15 ; INC LR15 1 ; DEC LR9 1 ; BNE LR9 CR0 pad_output ;;
{% endif %}
    {% if chunks > 1 %}SET LR2 LR4 ; {% endif %}BLT.S LR7 {{ cr.M }} row ;;
{% if n == 16 %}
{{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ qo }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR2 CR0 ; SET LR7 CR0 ;;
    DEC LR2 1 ; DEC LR7 1 ;;
{{ num('LR8',0x03020100) }}
{{ num('LR9',0x07060504) }}
pack_row:
{{ num('LR10',0x03020100) }}
{{ num('LR11',0x07060504) }}
    SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR5 7 ;;
    LD.MULT.CYCLIC LR2 {{ cr.packed_stage }} LR6 ; INC LR2 1 ;;
    BEQ CR0 CR0 pack_compute ;;
{# Each source stays live for both reshape halves before loading the next. #}
pack_item:
    LD.MULT.CYCLIC LR2 {{ cr.packed_stage }} LR6 ; INC LR2 1 ; ADDBI LRD10 8 ; ADDBI LRD8 -8 ;;
pack_compute:
    MULT.RC.VE LR6 LR0 0 LR0 {{ full }} {{ qo }} ; ACC.RESHAPE LRD8 LRD10 0 ;;
    MULT.RC.VE LR6 LR0 0 LR0 {{ full }} {{ qo }} ; ACC.RESHAPE LRD8 LRD10 0 ; ADDBI LRD8 8 ; ADDBI LRD10 8 ; INC LR4 1 ; BLT.S LR4 LR5 pack_item ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qo }} {{ cr.out0 }} LR7 ; INC LR7 1 ; ADDBI LRD8 -8 ; BLT.S LR2 {{ cr.M }} pack_row ;;
{% endif %}
    HALT ;;
