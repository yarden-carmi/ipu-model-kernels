{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set q = cr.qf_c ~ '.L' %}
{% set f = cr.full ~ '.L' %}
{% set t = cr.tail ~ '.L' %}
{% set tiles = (s0_n + 127) // 128 %}
{% set chunks = (s0_k + 127) // 128 %}
{% set lanes = (s0_k - 1) % 128 + 1 %}
{% macro v(op, scalar='CR1', fmt=q, ds=f) -%}
 MULT.VE LR0 {{ scalar }} 0 LR0 {{ ds }} {{ fmt }} ; ACC.{{ op }}
{%- endmacro %}
{% macro rc(op, src='CR1', slot='LR0', fmt=q) -%}
 MULT.RC.VE {{ slot }} {{ src }} 0 LR0 {{ f }} {{ fmt }} ; ACC.{{ op }}
{%- endmacro %}
{% macro vv(op, slot='LR0', src='R0') -%}
 MULT.RC.VV {{ slot }} {{ src }} 0 LR0 {{ f }} {{ q }} ; ACC.{{ op }}
{%- endmacro %}
{% macro aq(ptr, ds=f, act='identity') -%}
 ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ q }} {{ cr.tmp }} {{ ptr }}
{%- endmacro %}
{% macro digits(ptr, ds=f) %}
 {{ aq(ptr,ds) }} ;;
 LD.MULT R0 {{ ptr }} {{ cr.tmp }} ;;
 {{ v('SUB') }} ; {{ aq(ptr,ds) }} ; INC {{ ptr }} 1 ;;
 INC {{ ptr }} 1 ;;
{% endmacro %}
{% macro weight() -%}
 LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1
{%- endmacro %}
{% macro tap(last=false, branch='') %}
 {{ rc('ADD','LR6',fmt=qi) }}{% if not last %} ; {{ weight() }}{% endif %} ; INC LR6 1{{ branch }} ;;
{% endmacro %}
{% macro chunk(count,label) %}
 LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ; SET LR6 CR0 ;;
 {{ weight() }} ; DEC LR6 1 ;;
 {% if count > 1 %}
 SET LR7 CR0 ;;
 {% if count == 2 %}DEC LR7 1{% else %}INC LR7 {{ count - 3 }}{% endif %} ;;
 {{ label }}:
 {{ tap(false,' ; BLT.S LR6 LR7 ' ~ label) }}
 {% endif %}
 {{ tap(true) }}
{% endmacro %}
{% macro aggregate(first=false, cross=false) -%}
 {% if cross %}MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }}{% else %}MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }}{% endif %} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ f }}
{%- endmacro %}
{% macro average() %}
 SET LR9 CR0 ; {{ aq('LR0') }} ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ;;
 LD.MULT.CYCLIC LR0 {{ cr.c }} LR0 ;;
 {{ v('SUB') }} ; {{ aq('LR11') }} ;;
 {{ rc('ADD.FIRST','LR0') }} ; LD.MULT.CYCLIC LR11 {{ cr.c }} LR13 ;;
 {{ rc('ADD','LR0','LR13') }} ; LD.MULT R0 LR11 {{ cr.tmp }} ;;
 {{ rc('ADD','LR0') }} ;;
{% endmacro %}
{% macro center(ds) %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
 {{ v('ADD.FIRST') }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ v('ADD') }} ; LD.MULT.CYCLIC LR11 {{ cr.tmp }} LR13 ; DEC LR1 1 ;;
 {{ rc('SUB') }} ;;
 {{ rc('SUB',slot='LR13') }} ;;
 {{ digits('LR1',ds) }}
{% endmacro %}
{% macro affine(ds) %}
 LD.MULT R0 LR12 {{ cr.tmp }} ;;
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 {{ rc('ADD.FIRST','LR0') }} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 {{ rc('ADD','LR0') }} ; INC LR1 1 ; SET LR9 LR12 ;;
 INC LR9 1 ;;
 {{ digits('LR9',ds) }}
 DEC LR9 2 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR10 {{ cr.c }} ;;
 {{ vv('ADD.FIRST') }} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR13 ;;
 {{ vv('ADD','LR13') }} ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.c }} ;;
 {{ vv('ADD') }} ;;
 {{ vv('ADD','LR13') }} ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.c }} ;;
 {{ v('ADD') }} ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.c }} ;;
 {{ v('ADD') }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; INC LR14 1 ; INC LR10 1 ;;
{% endmacro %}

 SET LR0 CR0 ; SET LR2 CR0 ; SET LR5 CR0 ;;
 SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
 INC LR11 1 ; INC LR12 2 ; INC LR13 128 ;;
 SET LR14 CR0 ; SET LR9 CR0 ;;
 DEC LR14 1 ; DEC LR9 1 ;;
 {% for i in range(5) %}
 LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR9 ; INC LR9 1 ;;
 {% endfor %}
row:
 SET LR4 CR0 ; SET LR1 CR0 ; SET LR15 CR0 ;;
 INC LR1 4 ; INC LR15 {{ tiles }} ; DEC LR4 1 ;;
gemm_tile:
 SET LR3 LR2 ; {{ weight() }} ;;
 DEC LR3 1 ;;
 {{ rc('ADD.FIRST',fmt=qi) }} ;;
 {% if chunks > 1 %}
 SET LR8 CR0 ;;
 INC LR8 {{ chunks - 1 }} ;;
 gemm_chunk:
 {{ chunk(128,'full_tap') }}
 DEC LR8 1 ;;
 BNE LR8 CR0 gemm_chunk ;;
 {% endif %}
 {{ chunk(lanes,'tail_tap') }}
 LD.MULT R0 LR5 {{ cr.in1 }} ;;
 {{ v('ADD',fmt=qr) }} ; INC LR5 1 ;;
 {{ digits('LR1') }}
 DEC LR15 1 ;;
 BNE LR15 CR0 gemm_tile ;;
 SET LR2 LR3 ; SET LR1 CR0 ; SET LR15 CR0 ;;
 INC LR1 4 ; INC LR15 {{ 2 * tiles }} ; INC LR2 1 ;;
 {{ v('ADD.FIRST','CR0') }} ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ aggregate(true) }} ; INC LR1 1 ; DEC LR15 1 ;;
sum:
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ aggregate() }} ; INC LR1 1 ; DEC LR15 1 ;;
 BNE LR15 CR0 sum ;;
 {{ average() }}
 SET LR9 CR0 ;;
 {{ digits('LR9') }}
 SET LR1 CR0 ; SET LR15 CR0 ;;
 INC LR1 4 ; INC LR15 {{ tiles - 1 }} ;;
 {% if tiles > 1 %}
center_full:
 {{ center(f) }}
 DEC LR15 1 ;;
 BNE LR15 CR0 center_full ;;
 {% endif %}
 {{ center(t) }}
 SET LR1 CR0 ; SET LR15 CR0 ;;
 INC LR1 4 ; INC LR15 {{ tiles }} ;;
 {{ v('ADD.FIRST','CR0') }} ;;
variance:
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ; INC LR1 1 ;;
 MULT.RC.VS LR0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ;;
 {{ aggregate(cross=true) }} ;;
 {{ aggregate(cross=true) }} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR13 ;;
 MULT.RC.VS LR13 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ; INC LR1 1 ; DEC LR15 1 ;;
 BNE LR15 CR0 variance ;;
 LD.MULT R0 LR12 {{ cr.c }} ;;
 {{ v('ADD') }} ; {{ aq('LR12',cr.full ~ '.H',act='rsqrt') }} ;;
 SET LR1 CR0 ; SET LR10 CR0 ; SET LR15 CR0 ;;
 INC LR1 4 ; INC LR10 3 ; INC LR15 {{ tiles-1 }} ;;
 {% if tiles > 1 %}
affine_full:
 {{ affine(f) }}
 DEC LR15 1 ;;
 BNE LR15 CR0 affine_full ;;
 {% endif %}
 {{ affine(t) }}
 BLT.S LR5 {{ cr.end }} row ;;
 HALT ;;
