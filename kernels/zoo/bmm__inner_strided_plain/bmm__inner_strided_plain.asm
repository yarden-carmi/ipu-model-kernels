{% set full = cr.work ~ '.L' %}
{% set tail = cr.weights ~ '.L' %}
{% set logq = cr.work ~ '.H' %}
{% set wq = cr.weights ~ '.H' %}
{% set gapq = cr.single ~ '.H' %}
{% set peakq = cr.tiles ~ '.H' %}
{% set normq = cr.tiles ~ '.L' %}
{% set tiles = (s0_n + 127) // 128 %}
{% set rounds = 3 %}
{% macro imm(reg, n) %}
    SET {{ reg }} CR0 ;;
{% if n %}    INC {{ reg }} {{ n }} ;;{% endif %}
{% endmacro %}
{% macro aq(fn, ds, qf, offset) -%}
ACTIVATE.QUANTIZE {{ fn }} {{ ds }} {{ qf }} {{ cr.tmp }} {{ offset }}
{%- endmacro %}
{% macro lut(table) %}
    SUB LR14 LR0 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR14 ; INC LR14 1 ;;
{% endfor %}
{% endmacro %}
{% macro dot(first=false, more=true) -%}
    MULT.RC.VE LR0 LR12 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; INC LR12 1{% if more %} ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; INC LR10 {{ tiles }}{% endif %}
{%- endmacro %}
{% macro chunks() %}
{% for j in range(tiles) %}
    {{ imm('LR9',j) }}
    {{ caller(tail if j == tiles-1 else full, j) }}
{% endfor %}
{% endmacro %}
{% macro scalar(offset) %}
    {{ imm('LR13',offset) }}
    LD.MULT R1 LR13 {{ cr.tmp }} ;;
{% endmacro %}
{% macro vector(offset, reg='R0') %}
    SET LR14 LR9 ;;
    {% if offset %}INC LR14 {{ offset }} ; {% endif %}LD.MULT {{ reg }} LR14 {{ cr.tmp }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    INC LR1 128 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SUB LR8 LR0 CR1 ;;
head:
    SET LR2 LR3 ; SET LR7 CR0 ;;
{% for i in range((s0_m + 254) // 255) %}
    DEC LR7 {{ [s0_m - i * 255, 255] | min }} ;;
{% endfor %}
row:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% call(ds,j) chunks() %}
    ADD LR10 LR5 LR9 ; SUB LR12 LR4 CR1 ; SET LR11 CR0 ;;
    DEC LR10 {{ tiles }} ; INC LR11 {{ s0_k - 3 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; INC LR10 {{ tiles }} ;;
    {{ dot(true) }} ;;
reduce_{{ j }}:
    {{ dot() }} ; DEC LR11 1 ; BGT.S LR11 CR0 reduce_{{ j }} ;;
    {{ dot(false,false) }} ; {{ aq('identity',ds,logq,'LR9') }} ;;
    SET LR13 LR9 ; LD.MULT R1 LR9 {{ cr.tmp }} ;;
{% for part in range(1,4) %}
    MULT.VE LR1 CR1 0 LR0 {{ ds }} {{ logq }} ; ACC.SUB ; INC LR13 4 ; {{ aq('identity',ds,logq,'LR13') }} ;;
{% if part < 3 %}    LD.MULT R1 LR13 {{ cr.tmp }} ;;
{% endif %}
{% endfor %}
{% endcall %}

{# Split logits survive the peak search. The high-plane maximum minus its
   magnitude is a lower anchor; positive residual maxima refine it. #}
{% call(ds,j) chunks() %}
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ logq }} ; AGG.MAX{{ '.FIRST' if j == 0 else '' }} LR0 {{ ds }} ;;
{% endcall %}
    {{ imm('LR13',16) }}
    {{ aq('identity',cr.single ~ '.L',logq,'LR13') }} ;;
    LD.MULT R1 LR13 {{ cr.tmp }} ;;
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ logq }} ; ACC.SUB.FIRST ;;
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ logq }} ; ACC.MAX ; INC LR13 1 ; {{ aq('identity',cr.single ~ '.L',logq,'LR13') }} ;;

{% macro delta(ds, steps, negative=false) %}
{% set add = 'SUB' if negative else 'ADD' %}
{% set sub = 'ADD' if negative else 'SUB' %}
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    {{ scalar(16) }}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ logq }} ; ACC.{{ add }}.FIRST ;;
    MULT.EE LR1 CR1 0 LR0 {{ ds }} {{ logq }} ; ACC.{{ sub }} ; INC LR13 1 ; LD.MULT R1 LR13 {{ cr.tmp }} ;;
    MULT.EE LR1 CR1 0 LR0 {{ ds }} {{ logq }} ; ACC.{{ add }} ;;
{% for part in range(1,4) %}
    {{ vector(part*4) }}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ logq }} ; ACC.{{ add }} ;;
{% endfor %}
{% for r in range(steps) %}
{% if r == 0 %}    INC LR13 1 ; LD.MULT R1 LR13 {{ cr.tmp }} ;;
{% endif %}
    MULT.EE LR1 {{ cr.peel }} 0 LR0 {{ ds }} {{ peakq }} ; ACC.{{ sub }}{% if not loop.last %} ; INC LR13 1 ; LD.MULT R1 LR13 {{ cr.tmp }}{% endif %} ;;
{% endfor %}
{% endmacro %}

{% for r in range(rounds) %}
{% call(ds,j) chunks() %}
    {{ delta(ds,r) }}
    {{ imm('LR13',36) }}
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ logq }} ; ACC.MAX ; {{ aq('identity',ds,peakq,'LR13') }} ;;
    LD.MULT R0 LR13 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ peakq }} ; AGG.MAX.FIRST LR0 {{ ds }} ;;
    {{ imm('LR13',30+j) }}
    {{ aq('identity',cr.single ~ '.L',peakq,'LR13') }} ;;
{% endcall %}
{% for j in range(tiles) %}
    {{ scalar(30+j) }}
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ peakq }} ; ACC.MAX{{ '.FIRST' if j == 0 else '' }} ;;
{% endfor %}
    {{ imm('LR13',18+r) }}
    {{ aq('identity',cr.single ~ '.L',peakq,'LR13') }} ;;
{% endfor %}

    {{ lut(cr.lut_exp2) }}
    {{ imm('LR13',37) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ logq }} ; ACC.ADD.FIRST ; {{ aq('exp2',cr.single ~ '.L',peakq,'LR13') }} ;;
    LD.MULT R1 LR13 {{ cr.tmp }} ;;
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ peakq }} ; ACC.SUB.FIRST ;;
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ peakq }} ; ACC.SUB ;;
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ peakq }} ; ACC.SUB ;;
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ peakq }} ; ACC.SUB ; {{ aq('exp2',cr.single ~ '.L',peakq,'LR13') }} ;;
{% call(ds,j) chunks() %}
    {{ delta(ds,rounds,true) }}
    SET LR13 LR9 ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ logq }} ; ACC.MAX ; INC LR13 24 ; {{ aq('identity',ds,gapq,'LR13') }} ;;
    LD.MULT R0 LR13 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ gapq }} ; ACC.SUB ; INC LR13 4 ; {{ aq('identity',ds,gapq,'LR13') }} ;;
    LD.MULT R1 LR13 {{ cr.tmp }} ;;
    MULT.VE LR1 CR1 0 LR0 {{ ds }} {{ gapq }} ; ACC.SUB ; INC LR13 4 ; {{ aq('identity',ds,gapq,'LR13') }} ;;
    SUB LR14 LR13 CR1 ;;
    DEC LR14 3 ;;
    MULT.VE LR0 {{ cr.coeff }} 0 LR0 {{ ds }} {{ gapq }} ; ACC.SUB.FIRST ; LD.MULT R0 LR14 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.coeff }} 0 LR0 {{ ds }} {{ gapq }} ; ACC.SUB ; LD.MULT R0 LR13 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.coeff }} 0 LR0 {{ ds }} {{ gapq }} ; ACC.SUB ; INC LR13 8 ; {{ aq('exp2',ds,wq,'LR13') }} ;;
    {{ scalar(37) }}
    SET LR13 LR9 ;;
    INC LR13 40 ;;
    {{ imm('LR12',15) }}
phase_exp_{{ j }}:
    MULT.EE LR1 CR1 0 LR0 {{ ds }} {{ peakq }} ; ACC.SUB ; INC LR13 4 ; {{ aq('exp2',ds,wq,'LR13') }} ; DEC LR12 1 ; BGT.S LR12 CR1 phase_exp_{{ j }} ;;
{% endcall %}

{% macro root_load(offset) %}LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR0 ; INC LR14 {{ offset }}{% endmacro %}
{% macro squares(ds, reduction, first,j,tag) %}
    SET LR14 LR9 ;;
    {{ root_load(40) }} ;;
    {{ imm('LR12',14) }}
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ wq }} ; {% if reduction %}AGG.SUM{{ '.FIRST' if first else '' }} LR0 {{ ds }}{% else %}ACC.ADD.FIRST{% endif %} ; {{ root_load(4) }} ;;
phase_{{ tag }}_{{ j }}:
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ wq }} ; {% if reduction %}AGG.SUM LR0 {{ ds }}{% else %}ACC.ADD{% endif %} ; {{ root_load(4) }} ; DEC LR12 1 ; BGT.S LR12 CR1 phase_{{ tag }}_{{ j }} ;;
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ wq }} ; {% if reduction %}AGG.SUM LR0 {{ ds }}{% else %}ACC.ADD{% endif %} ;;
{% endmacro %}
{% call(ds,j) chunks() %}
    {{ squares(ds,true,j == 0,j,'sum') }}
{% endcall %}
    {{ lut(cr.lut_reciprocal) }}
    {{ imm('LR13',116) }}
    {{ aq('reciprocal',cr.single ~ '.L',peakq,'LR13') }} ;;
    LD.MULT R0 LR13 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ peakq }} ; ACC.ADD.FIRST ; INC LR13 1 ; {{ aq('identity',cr.single ~ '.L',normq,'LR13') }} ;;
    LD.MULT R1 LR13 {{ cr.tmp }} ;;
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ normq }} ; ACC.SUB ; INC LR13 1 ; {{ aq('identity',cr.single ~ '.L',normq,'LR13') }} ;;
{% call(ds,j) chunks() %}
    {{ squares(ds,false,false,j,'apply') }}
    SET LR14 LR9 ;;
    INC LR14 108 ; {{ aq('identity',ds,normq,'LR14') }} ;;
    LD.MULT R0 LR14 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ normq }} ; ACC.SUB ; INC LR14 4 ; {{ aq('identity',ds,normq,'LR14') }} ;;
    {{ scalar(117) }}
    LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ ds }} {{ normq }} ; ACC.ADD.FIRST ; DEC LR14 4 ; LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ ds }} {{ normq }} ; ACC.ADD ; INC LR13 1 ; LD.MULT R1 LR13 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ ds }} {{ normq }} ; ACC.ADD ; INC LR14 4 ; LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ ds }} {{ normq }} ; ACC.ADD ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ normq }} ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ;;
{% endcall %}
    INC LR2 {{ (in0_d2 + 127) // 128 }} ; INC LR7 1 ;;
    BLT.S LR7 CR0 row ;;
    INC LR6 1 ; INC LR5 {{ s0_k * tiles }} ; INC LR4 {{ s0_k }} ;;
    {{ imm('LR14',s0_b) }}
    BEQ LR6 LR14 done ;;
    BLT.S LR4 LR1 head ;;
    DEC LR4 128 ; INC LR3 1 ; B head ;;
done:
    HALT ;;
