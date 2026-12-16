{# The handed tensors are read as flat rows: rows = d0*d1*d2 softmax rows of n = d3 values, each row
   in ceil(n/128) lane chunks. Lane-3 form with the row count in d2. #}
{% set in0_d0 = 1 %}
{% set in0_d1 = 1 %}
{% set in0_d2 = rows %}
{% set in0_d3 = n %}
{% set out0_d0 = 1 %}
{% set out0_d1 = 1 %}
{% set out0_d2 = rows %}
{% set out0_d3 = n %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.scratch_qf ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set chunks = (n+127)//128 %}
{% set source = cr.in0 %}
{% set act = act_out0 | default('identity') %}
{% macro lut(table, clear3=false, prime=false) %}
    DEC LR5 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR5 ; INC LR5 1{% if clear3 and loop.last %} ; SET LR3 CR0{% endif %} ;;
{% endfor %}
    SET LR5 CR0{% if prime %} ; LD.MULT.CYCLIC LR0 {{ cr.roots }} LR6{% endif %} ;;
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
{% macro scan(tag) %}
{% if chunks <= 2 %}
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
    SET LR9 CR0 ;;
    INC LR9 7 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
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
{{ num('LR15', chunks) }}
{% if chunks == 1 %}
    SET LR4 LR2 ;;
{{ num('LR10', rows * chunks) }}
{% endif %}
row:
    SET LR7 CR0 ;;
    DEC LR7 1 ;;
{{ num('LR8', chunks - 1) }}
{% if chunks == 1 %}
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ source }} LR6 ; DEC LR5 1 ;;
{% else %}
    ADD LR4 LR2 CR1 ; LD.MULT.CYCLIC LR4 {{ source }} LR6 ;;
{% endif %}
{% call(ds,first,last,step) scan('max') %}
    MULT.RC.VE LR11 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX{% if first %}.FIRST{% endif %} LR0 {{ ds }}{% if last %} ; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR1{% if chunks == 1 %} ; LD.MULT R0 LR12 {{ cr.tmp }}{% endif %}{% else %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ source }} LR6{% endif %}{{ step }} ;;
{% endcall %}
{% if chunks > 1 %}
{{ lut(cr.lut_exp2) }}
    LD.MULT R1 LR1 {{ cr.tmp }} ; SET LR4 LR2 ; SET LR3 CR0 ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ source }} LR6 ; DEC LR3 1 ;;
    LD.MULT R0 LR12 {{ cr.tmp }} ;;
{% else %}
    LD.LUT 0 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
{% endif %}
{% call(ds,first,last,step) scan('exp') %}
{% if chunks > 1 and not first %}
    LD.MULT R0 LR12 {{ cr.tmp }} ;;
{% endif %}
    MULT.RC.VV LR11 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; INC LR12 1 ; LD.MULT R0 LR12 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; DEC LR12 1 {% if chunks == 1 %}; LD.LUT 1 {{ cr.lut_exp2 }} LR5 ; INC LR5 1{% endif %} ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD {% if chunks == 1 %}; LD.LUT 2 {{ cr.lut_exp2 }} LR5 ; INC LR5 1{% endif %} ;;
{% if chunks == 1 %}
    LD.LUT 3 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ; SET LR3 CR0 ;;
{% endif %}
    MULT.RC.VE LR13 LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR3 {% if chunks > 1 %}; INC LR3 1{% else %}; SET LR5 CR0{% endif %} ; SET LR9 CR0 ;;
    INC LR9 7 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
    ADD LR9 LR15 LR3 ; MULT.VE LR0 {{ 'CR0' if n % 128 == 0 else cr.tiny }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR9{% if not last %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ source }} LR6{% endif %}{% if not step %} ;;
{% else %} ;;
    DEC LR10 1 ; BNE LR10 CR1 exp_middle ;;
{% endif %}
{% endcall %}
{{ lut(cr.lut_reciprocal, true, true) }}
{{ num('LR9', chunks-1) }}
{% call(ds,first,last,step) scan('sum') %}
    LD.MULT R0 LR9 {{ cr.roots }} ; INC LR9 1 ;;
    MULT.RC.VV LR6 R0 0 LR0 {{ ds }} {{ root }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }}{% if last %} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ root }} {{ cr.tmp }} LR0{% else %} ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR6{% endif %}{{ step }} ;;
{% endcall %}
    {% if chunks > 1 %}SET LR3 CR0 ; {% endif %}LD.MULT R1 LR0 {{ cr.tmp }} ;;
{% if chunks > 1 %}    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR6 ;;
{% endif %}
{{ num('LR9', chunks-1) }}
{% call(ds,first,last,step) scan('norm') %}
    MULT.RC.VE LR6 LR13 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ root }} {{ cr.tmp }} LR0 ; LD.MULT R0 LR9 {{ cr.roots }} ; INC LR9 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR6 ;;
    MULT.RC.VV LR6 R0 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.scratch_qf }}.H {{ cr.staged }} LR7 ; INC LR7 1 ;;
    LD.MULT R0 LR7 {{ cr.staged }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.tiny }} 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.zero_ds }}.H {{ cr.staged }} LR8 ; INC LR8 1{% if not last %} ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR6{% endif %}{{ step }} ;;
{% endcall %}
    SET LR2 LR4 ; SET LR3 CR0 ; SET LR1 CR0 ;;
    INC LR1 128 ;;
{{ num('LR9', chunks) }}
    SET LR8 LR9 ;;
    SUB LR4 LR2 LR9 ;;
{{ num('LR9', 2 * chunks) }}
    ADD LR4 LR4 LR9 ;;
{% if chunks > 1 %}{{ num('LR10', 7) }}{% endif %}
{{ num('LR12', chunks) }}
{% macro output_chunk(ds) %}
    LD.MULT R0 LR3 {{ cr.staged }} ; INC LR4 1 ;;
    LD.MULT R1 LR8 {{ cr.staged }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.scratch_qf }}.H {{ cr.staged }} LR4 ; INC LR3 1 ;;
{% if chunks > 1 %}{{ num('LR10', rows * chunks) }}{% endif %}
    ADD LR9 LR10 LR4 ; MULT.VE LR1 CR1 0 LR0 {{ full }} {{ cr.zero_ds }}.H ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.zero_ds }}.H {{ cr.staged }} LR9 ; INC LR8 1 ;;
{% endmacro %}
{% if chunks > 1 and chunks <= 2 %}
{% for i in range(chunks - 1) %}
{{ output_chunk(full) }}
{% endfor %}
{% elif chunks > 1 %}
    DEC LR12 1 ;;
row_output:
{{ output_chunk(full) }}
    DEC LR12 1 ; BNE LR12 CR1 row_output ;;
{% endif %}
{{ output_chunk(tail) }}
{{ num('LR9', 2 * chunks) }}
    SUB LR4 LR4 LR9 ;;
{{ num('LR9', rows * chunks - 1) }}
    SET LR1 CR1 ; SET LR12 CR0 ;;
    INC LR12 5 ; BLT.S LR2 LR9 row ;;
    SET LR7 CR0 ; SET LR10 CR0 ;;
    DEC LR7 1 ; INC LR10 7 ; SET LR0 CR0 ;;
    SET LR1 CR0 ;;
    INC LR1 128 ;;
{{ num('LR2', 2 * chunks) }}
{{ num('LR8', (rows + 2) * chunks) }}
{{ num('LR12', rows) }}
direct_row:
{{ num('LR14', chunks + 1) }}
direct_chunk:
    LD.MULT R0 LR2 {{ cr.staged }} ;;
    LD.MULT R1 LR8 {{ cr.staged }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.ADD.FIRST ;;
    MULT.VE LR1 CR1 0 LR0 {{ full }} {{ cr.zero_ds }}.H ; ACC.ADD ; LD.MULT R0 LR10 {{ cr.tmp }} ; DEC LR14 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR7 ; INC LR7 1 ; INC LR2 1 ; INC LR8 1 ; BNE LR14 CR1 direct_chunk ;;
    DEC LR12 1 ; BNE LR12 CR1 direct_row ;;
    HALT ;;
