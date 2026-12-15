{# Read each handed lane-3 row in place. #}
{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.scratch_qf ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set chunks = (n+127)//128 %}
{% set direct = n == in0_d3 and n % 128 == 0 and in0_d2 % 4 == 0 %}
{% set source = cr.in0 if direct else cr.staged %}
{% set act = act_out0 | default('identity') %}
{% macro lut(table, clear3=false, prime=false, defer_reset=false) %}
    DEC LR5 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR5 ; INC LR5 1{% if clear3 and loop.last %} ; SET LR3 CR0{% endif %} ;;
{% endfor %}
{% if not defer_reset %}    SET LR5 CR0{% if prime %} ; LD.MULT.CYCLIC LR0 {{ cr.roots }} LR6{% endif %} ;;
{% elif prime %}    LD.MULT.CYCLIC LR0 {{ cr.roots }} LR6 ;;
{% endif %}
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
{# Gather one logical row from the lane-2 input into the original row engine. #}
{% macro gather_lanes(count, label) %}
    SET LR1 CR0 ;;
{{ num('LR9',count) }}
gather_lane_{{ label }}:
    SET LR13 LR2 ;;
{% for c in range(chunks) %}
    SET LR8 CR0 ; LD.MULT R0 LR13 {{ cr.in0 }} ;;
    DEC LR8 1 ;;
{% if [128, n-c*128] | min != 128 %}
{{ num('LR10', [128, n-c*128] | min - 1) }}
{% endif %}
{% if [128, n-c*128] | min > 1 %}
{% if [128, n-c*128] | min != 128 %}
    DEC LR10 1 ;;
    DEC LR10 1 ;;
{% endif %}
gather_element_{{ label }}_{{ c }}:
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR8 {{ one }} ; LD.MULT R0 LR13 {{ cr.in0 }} ; ADD LR13 LR13 LR11 ; INC LR8 1 ; BLT.S LR8 {{ cr.gather_limit if [128, n-c*128] | min == 128 else 'LR10' }} gather_element_{{ label }}_{{ c }} ;;
{% endif %}
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR8 {{ one }} ; ACTIVATE.QUANTIZE identity {{ tail if loop.last else full }} {{ q }} {{ cr.staged }} LR3 ; INC LR3 1 ; INC LR8 1 ;;
{% if not loop.last %}    ADD LR13 LR13 LR11 ;;{% endif %}
{% endfor %}
    INC LR1 1 ; DEC LR9 1 ; BNE LR9 CR1 gather_lane_{{ label }} ;;
{% endmacro %}
{% if not direct %}
{% macro packed_group(count, label) %}
{% for slot in range(count) %}
{% for c in range(chunks) %}
    SET LR8 CR0 ;;
    DEC LR8 1 ;;
{% set off = slot * in0_d3 + c * 128 %}
{% set length = [128, n-c*128] | min %}
{% set first = [length, 128 - off % 128] | min %}
{% for part in range(2) %}
{% set size = first if part == 0 else length-first %}
{% if size %}
    SET LR13 LR2 ;;
{{ num('LR9', off // 128 + part) }}
    ADD LR13 LR13 LR9 ; LD.MULT R0 LR13 {{ cr.in0 }} ;;
{{ num('LR1', off % 128 if part == 0 else 0) }}
    DEC LR1 1 ;;
{% if size <= 32 %}
{% for i in range(size) %}
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR8 {{ one }} ; INC LR8 1 ; INC LR1 1 ;;
{% endfor %}
{% else %}
{{ num('LR9', size-1) }}
packed_{{label}}_{{slot}}_{{c}}_{{part}}:
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR8 {{ one }} ; INC LR8 1 ; INC LR1 1 ; DEC LR9 1 ; BNE LR9 CR0 packed_{{label}}_{{slot}}_{{c}}_{{part}} ;;
{% endif %}
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ tail if loop.last else full }} {{ q }} {{ cr.staged }} LR3 ; INC LR3 1 ;;
{% endfor %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
{{ num('LR6', in0_d0) }}
gather_batch:
{{ num('LR12', in0_d1) }}
gather_channel:
{% if in0_d2 // 4 %}
{{ num('LR14', in0_d2 // 4) }}
gather_group:
{{ packed_group(4, 'full') }}
{{ num('LR10', (4 * in0_d3 + 127)//128) }}
    ADD LR2 LR2 LR10 ; DEC LR14 1 ; BNE LR14 CR1 gather_group ;;
{% endif %}
{% if in0_d2 % 4 %}
{{ packed_group(in0_d2 % 4, 'tail') }}
{{ num('LR10', (4 * in0_d3 + 127)//128) }}
    ADD LR2 LR2 LR10 ;;
{% endif %}
    DEC LR12 1 ; BNE LR12 CR1 gather_channel ;;
    DEC LR6 1 ; BNE LR6 CR1 gather_batch ;;
{% endif %}
    SET LR2 CR0 ; SET LR3 CR0 ;;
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
{% if chunks == 1 %}
    SET LR4 LR2 ;;
{% endif %}
row:
{% if chunks == 1 %}
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ source }} LR6 ; DEC LR5 1 ;;
{% else %}
    ADD LR4 LR2 CR1 ; LD.MULT.CYCLIC LR4 {{ source }} LR6 ;;
{% endif %}
{% call(ds,first,last,step) scan('max') %}
    MULT.RC.VE LR11 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX{% if first %}.FIRST{% endif %} LR0 {{ ds }}{% if last %} ; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR1{% if chunks == 1 %} ; LD.MULT R0 LR12 {{ cr.tmp }}{% endif %}{% else %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ source }} LR6{% endif %}{{ step }} ;;
{% endcall %}
{% if chunks > 1 %}
{{ lut(cr.lut_exp2, defer_reset=true) }}
    LD.MULT R1 LR1 {{ cr.tmp }} ; SET LR4 LR2 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ source }} LR6 ; DEC LR3 1 ;;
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
    MULT.RC.VE LR13 LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR3 {% if chunks > 1 %}; INC LR3 1{% endif %}{% if not last %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ source }} LR6{% endif %}{% if not step %} ;;
{% else %} ;;
    DEC LR10 1 ; BNE LR10 CR1 exp_middle ;;
{% endif %}
{% endcall %}
{% if chunks == 1 %}    SET LR5 CR0 ;;{% endif %}
{{ lut(cr.lut_reciprocal, true, true, true) }}
{% call(ds,first,last,step) scan('sum') %}
    MULT.RC.VS LR6 0 LR0 {{ ds }} {{ root }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }}{% if first %} ; SET LR5 CR0{% endif %}{% if last %} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ root }} {{ cr.tmp }} LR0{% else %} ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR6{% endif %}{{ step }} ;;
{% endcall %}
    SET LR3 CR0 ; LD.MULT R1 LR0 {{ cr.tmp }} ;;
{% if chunks > 1 %}    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR6 ;;
{% endif %}
{% call(ds,first,last,step) scan('norm') %}
    MULT.RC.VE LR6 LR13 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR6 R0 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR7 ; INC LR7 1{% if not last %} ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR6{% endif %}{{ step }} ;;
{% endcall %}
    {% if chunks > 1 %}SET LR2 LR4 ; {% endif %}BLT.S LR7 {{ cr.M }} row ;;
    HALT ;;
