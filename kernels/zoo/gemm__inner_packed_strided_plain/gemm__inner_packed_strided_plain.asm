{% set ds = cr.dsq ~ '.L' %}
{% set q = cr.dsq ~ '.H' %}
{% set chunks = s0_n // 128 %}
{% set stat = 6 * chunks %}
{% set scale = 6 * chunks %}
{% macro at(reg, i) %}
 SET {{ reg }} CR0 ;;
 {% if i %}INC {{ reg }} {{ i }} ;;{% endif %}
{% endmacro %}
{% macro ve(op='ADD', first=false, fmt=q, ra='LR0') -%}
 MULT.VE {{ ra }} CR1 0 LR0 {{ ds }} {{ fmt }} ; ACC.{{ op }}{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro vv(slot, op='ADD', first=false) -%}
 MULT.RC.VV {{ slot }} R0 0 LR0 {{ ds }} {{ q }} ; ACC.{{ op }}{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro store(ptr, fmt=q, fn='identity', dest=cr.tmp) -%}
 ACTIVATE.QUANTIZE {{ fn }} {{ ds }} {{ fmt }} {{ dest }} {{ ptr }}
{%- endmacro %}
{# Store consecutive precision planes; leave the pointer on the last. #}
{% macro encode(ptr, count=3) %}
 {{ store(ptr) }} ;;
 {% for i in range(count - 1) %}
 LD.MULT R0 {{ ptr }} {{ cr.tmp }} ;;
 {{ ve('SUB') }} ; INC {{ ptr }} 1 ; {{ store(ptr) }} ;;
 {% endfor %}
{% endmacro %}
{% macro average() %}
 {{ at('LR1', stat) }}
 {{ encode('LR1') }}
 {{ at('LR2', scale) }}
 {% for i in range(3) %}
 LD.MULT.CYCLIC LR2 {{ cr.aff }} {{ ['LR0','LR8','LR9'][i] }} ;;
 INC LR2 1 ;;
 {% endfor %}
 {{ at('LR1', stat) }}
 {% for i in range(3) %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {% for slot in ['LR0','LR8','LR9'] %}
 MULT.RC.VE {{ slot }} LR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD{{ '.FIRST' if i == 0 and loop.first else '' }}{% if loop.last %} ; INC LR1 1{% endif %} ;;
 {% endfor %}
 {% endfor %}
{% endmacro %}
{% macro weight(scalar, first=false, step=false, branch=false) %}
 {% for p in range(2) %}
 MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first and loop.first else '' }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% if step and loop.first %} ; INC LR3 1{% endif %}{% if branch and loop.last %} ; BNE LR3 LR5 lane{% endif %} ;;
 {% endfor %}
{% endmacro %}

 SET LR0 CR0 ; SET LR12 CR0 ;;
 SET LR13 CR0 ; SET LR14 CR0 ; SET LR8 CR0 ;;
 INC LR8 128 ;;
 ADD LR9 LR8 LR8 ;;
 {% for j in range(5) %}
 LD.LUT {{ j }} {{ cr.lut_rsqrt }} LR14{% if not loop.first %} ; INC LR14 1{% endif %} ;;
 {% endfor %}
 SET LR14 CR0 ;;
row:
 SET LR4 CR0 ; SET LR7 LR13 ; SET LR10 CR0 ;;
 LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
tile:
 {{ weight('CR1', true) }}
 {# The merge view walks flat logical storage, including across head boundaries. #}
 SET LR6 LR12 ; SET LR2 {{ cr.groups }} ; SET LR15 LR14 ;;
head:
 LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR3 LR15 ; SET LR5 LR15 ;;
 DEC LR3 1 ; INC LR5 {{ in0_d3 - 1 }} ;;
lane:
 {{ weight('LR3', step=true, branch=true) }}
 DEC LR2 1 ; INC LR15 {{ in0_d3 }} ;;
 BLT.S LR15 LR8 head_next ;;
 SET LR15 CR0 ; INC LR6 1 ;;
head_next:
 BNE LR2 CR0 head ;;
 {# Preserve the linear result across addition of the independently formatted residual. #}
 LD.MULT R0 LR7 {{ cr.in1 }} ;;
 {{ ve(fmt=cr.qf_in1 ~ '.L') }} ; INC LR7 1 ;;
 {{ encode('LR10') }}
 INC LR10 1 ; ADD LR1 LR13 {{ cr.tiles }} ;;
 BLT.S LR7 LR1 tile ;;

 {# Reduce the sum, then center in three precision planes. #}
 SET LR10 CR0 ; SET LR7 {{ cr.tiles }} ;;
 MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ;;
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.SUM.FIRST LR0 {{ ds }} ; INC LR10 1 ;;
 B sum_tail ;;
sum_chunk:
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.SUM LR0 {{ ds }} ; INC LR10 1 ;;
sum_tail:
 {% for p in range(2) %}
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.SUM LR0 {{ ds }} ; INC LR10 1{% if loop.last %} ; DEC LR7 1{% endif %} ;;
 {% endfor %}
 BNE LR7 CR0 sum_chunk ;;
 {{ average() }}
 {{ at('LR1', stat) }}
 {{ encode('LR1') }}
 {{ at('LR2', 0) }}
 {% for slot in ['LR0','LR8','LR9'] %}
 {% if loop.first %}{{ at('LR1', stat) }}{% endif %}
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} {{ slot }} ;;
 INC LR1 1 ;;
 {% endfor %}
 {{ at('LR10', 3 * chunks) }}
 SET LR7 {{ cr.tiles }} ;;
 MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ;;
center:
 {% for p in range(3) %}
 LD.MULT R0 LR2 {{ cr.tmp }} ;;
 {{ ve(first=loop.first) }} ; INC LR2 1 ;;
 {% endfor %}
 {% for slot in ['LR0','LR8','LR9'] %}
 MULT.RC.VE {{ slot }} CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
 {% endfor %}
 {{ encode('LR10') }}
 INC LR10 1 ; DEC LR7 1 ;;
 BNE LR7 CR0 center ;;

 {# Sum the squares, including cross terms of the centered precision planes. #}
 {{ at('LR10', 3 * chunks) }}
 SET LR7 {{ cr.tiles }} ;;
 LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ ds }} {{ q }} ; AGG.SUM.FIRST LR0 {{ ds }} ;;
 B var_cross ;;
var_chunk:
 LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ ds }} {{ q }} ; AGG.SUM LR0 {{ ds }} ;;
var_cross:
 {% for p in range(1,3) %}
 INC LR10 1 ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {% for slot in ['LR0','LR0'] + (['LR8','LR8'] if p == 2 else []) %}
 MULT.RC.VV {{ slot }} R0 0 LR0 {{ ds }} {{ q }} ; AGG.SUM LR0 {{ ds }} ;;
 {% endfor %}
 LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR8 ;;
 MULT.RC.VS LR8 0 LR0 {{ ds }} {{ q }} ; AGG.SUM LR0 {{ ds }} ;;
 {% endfor %}
 INC LR10 1 ; DEC LR7 1 ;;
 BNE LR7 CR0 var_chunk ;;
 {{ average() }}
 {# Average leaves the constant pointer on epsilon. #}
 LD.MULT R0 LR2 {{ cr.aff }} ;;
 {{ ve() }} ;;
 {{ at('LR1', stat + 3) }}
 {{ store('LR1', fn='rsqrt') }} ;;
 {{ at('LR1', stat) }}
 {{ encode('LR1', 2) }}
 {# Refine r via r + r * (1 - variance * r^2) / 2. #}
 {{ at('LR1', stat + 3) }}
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR9 ;;
 MULT.RC.VS LR9 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; INC LR1 1 ;;
 {{ encode('LR1', 2) }}
 {{ at('LR1', stat) }}
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR8 ; INC LR2 1 ;;
 LD.MULT R0 LR2 {{ cr.aff }} ;;
 {{ ve(first=true) }} ; INC LR2 1 ;;
 {{ at('LR1', stat + 4) }}
 {% for p in range(2) %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ vv('LR0','SUB') }} ;;
 {{ vv('LR8','SUB') }} ; INC LR1 1 ;;
 {% endfor %}
 {{ store('LR1') }} ;;
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR2 {{ cr.aff }} ;;
 {{ vv('LR0',first=true) }} ; {{ store('LR1') }} ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ vv('LR9',first=true) }} ;;
 MULT.RC.VE LR9 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ;;
 {{ at('LR1', stat) }}
 {{ encode('LR1') }}

 {# Normalize the centered vectors then apply the folded affine planes. #}
 {{ at('LR10', 3 * chunks) }}
 SET LR7 LR13 ; SET LR2 CR0 ; SET LR5 {{ cr.tiles }} ;;
affine:
 {{ at('LR1', stat) }}
 {% for slot in ['LR0','LR8','LR9'] %}
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} {{ slot }} ;;
 INC LR1 1 ;;
 {% endfor %}
 {% for p in range(3) %}
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {% for slot in ['LR0','LR8','LR9'] %}
 {{ vv(slot,first=p == 0 and loop.first) }}{% if loop.last %} ; INC LR10 1{% endif %} ;;
 {% endfor %}
 {% endfor %}
 {{ at('LR1', stat + 3) }}
 {{ encode('LR1') }}
 {{ at('LR1', stat + 3) }}
 {% for slot in ['LR0','LR8','LR9'] %}
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} {{ slot }} ;;
 INC LR1 1 ;;
 {% endfor %}
 {% for p in range(3) %}
 LD.MULT R0 LR2 {{ cr.aff }} ;;
 {% for slot in ['LR0','LR8','LR9'] %}
 {{ vv(slot,first=p == 0 and loop.first) }}{% if loop.last %} ; INC LR2 1{% endif %} ;;
 {% endfor %}
 {% endfor %}
 {% for p in range(3) %}
 LD.MULT R0 LR2 {{ cr.aff }} ;;
 {{ ve() }} ; INC LR2 1{% if loop.last %} ; {{ store('LR7',cr.qf_out0 ~ '.L',act_out0 | default('identity'),cr.out0) }}{% endif %} ;;
 {% endfor %}
 INC LR7 1 ; DEC LR5 1 ;;
 BNE LR5 CR0 affine ;;

 SET LR13 LR7 ; SET LR14 LR15 ; SET LR12 LR6 ;;
 BLT.S LR13 {{ cr.end }} row ;;
 HALT ;;
