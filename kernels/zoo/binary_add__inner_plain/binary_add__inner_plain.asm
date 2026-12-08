{% set k = s2_channels // 128 %}
{% set ds = cr.ds_full ~ '.L' %}
{% set q = cr.qf_coeff ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% macro at(r,n) %}
SET {{ r }} CR0 ;;
{% if n %}INC {{ r }} {{ n }} ;;{% endif %}
{% endmacro %}
{% macro vec(acc='ADD', fmt=q, scale='CR1') -%}
MULT.VE LR0 {{ scale }} 0 LR0 {{ ds }} {{ fmt }} ; ACC.{{ acc }}
{%- endmacro %}
{% macro rc(slot,acc='ADD',reg='R0') -%}
MULT.RC.VV {{ slot }} {{ reg }} 0 LR0 {{ ds }} {{ q }} ; ACC.{{ acc }}
{%- endmacro %}
{% macro save(p,fn='identity') -%}
ACTIVATE.QUANTIZE {{ fn }} {{ ds }} {{ q }} {{ cr.tmp }} {{ p }}
{%- endmacro %}
{% macro encode(p) %}
{{ save(p) }} ;;
LD.MULT R0 {{ p }} {{ cr.tmp }} ;;
{{ vec('SUB') }} ; INC {{ p }} 1 ; {{ save(p) }} ;;
{% endmacro %}
{% macro avg(eps=false) %}
{# The reduced total is in accumulator lane 0. Broadcast both pieces. #}
{{ save('LR0') }} ; SET LR10 LR14 ;;
LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR3 ;;
INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR4 ;;
INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.coeff }} LR8 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
{{ vec('SUB') }} ; {{ save('LR15') }} ;;
{% for slot in ['LR3','LR4','LR8'] %}
MULT.RC.VE {{ slot }} LR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %}{% if loop.last %} ; LD.MULT R0 LR15 {{ cr.tmp }}{% endif %} ;;
{% endfor %}
MULT.RC.VE LR3 LR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ;;
MULT.RC.VE LR4 LR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD{% if eps %} ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.coeff }}{% endif %} ;;
{% endmacro %}
SET LR0 CR0 ; SET LR2 CR0 ; SET LR15 CR1 ;;
{{ at('LR3',128) }}
SET LR4 LR3 ;;
INC LR4 128 ; SET LR8 LR3 ;;
INC LR8 128 ;;
INC LR8 128 ;;
{% for j in range(5) %}
{% if j %}INC LR5 1{% else %}SET LR5 CR0{% endif %} ; LD.LUT {{ j }} {{ cr.lut_rsqrt }} LR5 ;;
{% endfor %}

row_loop:
SET LR5 LR2 ; SET LR9 CR0 ;;
INC LR9 8 ; LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR10 LR5 LR12 ;;
{% for j in range(k) %}
{{ vec('ADD.FIRST',iq) }} ; LD.MULT R0 LR5 {{ cr.coeff }} ;;
{{ vec() }} ; LD.MULT R0 LR10 {{ cr.coeff }} ;;
{{ vec() }} ; {{ save('LR9') }} ;;
LD.MULT R0 LR9 {{ cr.tmp }} ;;
{{ vec('SUB') }} ; INC LR9 1 ; INC LR5 1 ; INC LR10 1 ; {{ save('LR9') }}{% if not loop.last %} ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
{% if not loop.last %}INC LR9 1 ;;{% endif %}
{% endfor %}
SET LR9 CR0 ;;
INC LR9 8 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
{% for j in range(2*k) %}
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }}{% if not loop.last %} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }}{% endif %} ;;
{% endfor %}
{{ avg() }}
{{ at('LR1',2) }}
{{ encode('LR1') }}
{{ at('LR1',2) }}
LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ;;
{{ at('LR9',8) }}
{% for j in range(k) %}
LD.MULT R0 LR9 {{ cr.tmp }} ;;
{{ vec('ADD.FIRST') }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
{{ vec() }} ; DEC LR9 1 ;;
{% for slot in ['LR3','LR4'] %}
MULT.RC.VE {{ slot }} CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
{% endfor %}
{{ encode('LR9') }}
INC LR9 1 ;;
{% endfor %}

{{ at('LR9',8) }}
LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3 ;;
{% for j in range(k) %}
MULT.RC.VS LR3 0 LR0 {{ ds }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ ds }} {{ q }} ; AGG.SUM LR0 {{ ds }} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR4 ;;
MULT.RC.VV LR3 R0 0 LR0 {{ ds }} {{ q }} ; AGG.SUM LR0 {{ ds }} ;;
MULT.RC.VS LR4 0 LR0 {{ ds }} {{ q }} ; AGG.SUM LR0 {{ ds }}{% if not loop.last %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3{% endif %} ;;
{% endfor %}
{{ avg(true) }}
SET LR1 CR0 ;;
{{ vec() }} ; INC LR1 4 ; {{ save('LR1','rsqrt') }} ;;
{# Newton correction: seed + seed * (1 - variance * seed²) / 2. #}
{{ save('LR0') }} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR8 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
{{ vec('SUB') }} ; {{ save('LR15') }} ;;
MULT.RC.VS LR8 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; {{ save('LR1') }} ;;
LD.MULT R0 LR1 {{ cr.tmp }} ;;
{{ vec('SUB') }} ; INC LR1 1 ; {{ save('LR1') }} ; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR3 ;;
LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR4 ; INC LR10 1 ;;
LD.MULT R0 LR10 {{ cr.coeff }} ;;
{{ vec('ADD.FIRST') }} ; DEC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
{{ rc('LR3','SUB') }} ;;
{{ rc('LR4','SUB') }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
{{ rc('LR3','SUB') }} ; {{ save('LR1') }} ;;
LD.MULT R0 LR1 {{ cr.tmp }} ;;
{{ rc('LR8','ADD.FIRST') }} ; {{ save('LR1') }} ;;
LD.MULT R0 LR1 {{ cr.tmp }} ;;
{{ vec('ADD.FIRST',q,cr.half) }} ;;
MULT.RC.VE LR8 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; SET LR1 CR0 ;;
{{ encode('LR1') }}
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR3 ;;
LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR4 ;;

SET LR5 LR2 ; SET LR11 LR13 ;;
{{ at('LR9',8) }}
{% for j in range(k) %}
LD.MULT R0 LR11 {{ cr.coeff }} ; ADD LR10 LR11 {{ cr.k }} ;;
{{ rc('LR3','ADD.FIRST') }} ;;
{{ rc('LR4') }} ; LD.MULT R0 LR10 {{ cr.coeff }} ;;
{{ rc('LR3') }} ;;
{{ rc('LR4') }} ; SET LR1 CR0 ;;
INC LR1 4 ;;
{{ encode('LR1') }}
DEC LR1 1 ; LD.MULT R1 LR1 {{ cr.tmp }} ;;
INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8 ;;
{{ rc('LR8','ADD.FIRST','R1') }} ; INC LR9 1 ;;
{{ rc('LR8') }} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8 ;;
{{ rc('LR8','ADD','R1') }} ; INC LR9 1 ; ADD LR10 LR10 {{ cr.k }} ;;
{{ rc('LR8') }} ; LD.MULT R0 LR10 {{ cr.coeff }} ;;
{{ vec() }} ; ADD LR10 LR10 {{ cr.k }} ; LD.MULT R0 LR10 {{ cr.coeff }} ;;
{{ vec() }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ oq }} {{ cr.out0 }} LR5 ;;
INC LR5 1 ; INC LR11 1 ;;
{% endfor %}
SET LR2 LR5 ; BLT.S LR5 LR12 row_loop ;;
HALT ;;
