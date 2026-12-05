{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set ds = cr.lane_ds ~ '.L' %}
{% set slots = ['LR0','LR8','LR9','LR10'] %}
{% macro at(reg, n) %}
 SET {{ reg }} CR0 ;;
 {% if n %}INC {{ reg }} {{ n }} ;;{% endif %}
{% endmacro %}
{% macro v(op='ADD', first=false, fmt=q, scale='CR1', src='LR0') -%}
 MULT.VE {{ src }} {{ scale }} 0 LR0 {{ ds }} {{ fmt }} ; ACC.{{ op }}{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro rc(slot, op='ADD', first=false, fmt=q) -%}
 MULT.RC.VE {{ slots[slot] }} CR1 0 LR0 {{ ds }} {{ fmt }} ; ACC.{{ op }}{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro product(slot, reg='R0', op='ADD', first=false) -%}
 MULT.RC.VV {{ slots[slot] }} {{ reg }} 0 LR0 {{ ds }} {{ q }} ; ACC.{{ op }}{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro square(slot, fmt=q) -%}
 MULT.RC.VS {{ slots[slot] }} 0 LR0 {{ ds }} {{ fmt }}
{%- endmacro %}
{% macro subtract_products(terms) %}
 {% for slot, reg in terms %}{{ product(slot,reg,'SUB') }} ;;{% endfor %}
{% endmacro %}
{% macro aq(activation='identity') -%}
 ACTIVATE.QUANTIZE {{ activation }} {{ ds }} {{ q }} {{ cr.tmp }} LR1
{%- endmacro %}
{% macro save(n, pieces=2, activation='identity') %}
 {{ at('LR1',n) }}
 {{ aq(activation) }} ;;
 {% for k in range(pieces-1) %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ v('SUB') }} ; INC LR1 1 ; {{ aq() }} ;;
 {% endfor %}
{% endmacro %}
{% macro load(n, regs) %}
 {{ at('LR1',n) }}
 {% for reg in regs %}
 {% if not loop.first %}INC LR1 1 ; {% endif %}{% if reg in ['R0','R1'] %}LD.MULT {{ reg }} LR1 {{ cr.tmp }}{% else %}LD.MULT.CYCLIC LR1 {{ cr.tmp }} {{ slots[reg] }}{% endif %} ;;
 {% endfor %}
{% endmacro %}
{% macro average() %}
 {{ save(0,3) }}
 {{ load(0,[0,1,2]) }}
 SET LR6 CR0 ; LD.MULT R0 LR6 {{ cr.crow }} ;;
 {{ product(0,first=true) }} ;;
 {{ product(1) }} ;;
 {{ product(2) }} ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.crow }} ;;
 {{ product(0) }} ;;
 {{ product(1) }} ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.crow }} ;;
 {{ product(0) }} ;;
{% endmacro %}
{% macro refine() %}
 {# Form variance * inv first, avoiding the wider range of inv squared. #}
 {{ load(10,[0,1]) }}
 {{ load(8,['R0','R1']) }}
 {{ product(0,first=true) }} ;;
 {{ product(1) }} ;;
 {{ product(0,'R1') }} ;;
 {{ product(1,'R1') }} ;;
 {{ save(12,2) }}
 {{ load(12,['R0','R1']) }}
 SET LR6 CR1 ; LD.MULT.CYCLIC LR6 {{ cr.epsilon }} LR9 ;;
 {{ rc(2,first=true) }} ;;
 {{ subtract_products([(0,'R0'),(1,'R0'),(0,'R1'),(1,'R1')]) }}
 {{ save(12,2) }}
 {{ load(12,['R0','R1']) }}
 {{ product(0,first=true) }} ;;
 {{ product(1) }} ;;
 {{ product(0,'R1') }} ;;
 {{ product(1,'R1') }} ;;
 {{ save(12,2) }}
 {{ load(12,['R0','R1']) }}
 {{ v(first=true,scale=cr.half) }} ;;
 {{ v(scale=cr.half,src='LR8') }} ;;
 {{ rc(0) }} ;;
 {{ rc(1) }} ;;
 {{ save(10,2) }}
{% endmacro %}
{% macro moments(squared) %}
 SET LR3 LR2 ; SET LR5 CR1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
 {% if squared %}{{ square(0,iq) }} ; ACC.ADD.FIRST{% else %}{{ rc(0,first=true,fmt=iq) }}{% endif %} ; BLT.S LR5 {{ cr.channels }} next_{{ squared | int }} ;;
 B end_{{ squared | int }} ;;
 next_{{ squared | int }}:
 ADD LR3 LR3 LR12 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR5 1 ;;
 {% if squared %}{{ square(0,iq) }} ; ACC.ADD{% else %}{{ rc(0,fmt=iq) }}{% endif %} ; BLT.S LR5 {{ cr.channels }} next_{{ squared | int }} ;;
 end_{{ squared | int }}:
 {{ average() }}
{% endmacro %}
{# Scratch: 0..2 temporary sum; 3..5 mean; 6..8 second moment (8 reused);
   8..9 variance; 10..11 inverse; 12..14 affine temporaries. #}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
 INC LR8 128 ; SET LR11 CR0 ;;
 ADD LR9 LR8 LR8 ;;
 ADD LR10 LR9 LR8 ;;
 {% for k in range(5) %}
 {% if k %}INC LR11 1 ; {% endif %}LD.LUT {{ k }} {{ cr.lut_rsqrt }} LR11 ;;
 {% endfor %}
 tile_loop:
 {{ moments(false) }}
 {{ save(3,3) }}
 {{ moments(true) }}
 {{ save(6,3) }}

 {# E[x²] - mean² + epsilon, retaining residuals at stores. #}
 {{ load(3,[0,1,2]) }}
 {{ load(6,['R0']) }}
 {{ v(first=true) }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ v() }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ v() }} ;;
 {{ load(3,['R0','R1']) }}
 {{ subtract_products([(0,'R0'),(1,'R0'),(1,'R0'),(2,'R0'),(2,'R0')]) }}
 {{ product(1,'R1','SUB') }} ; LD.MULT R0 LR0 {{ cr.epsilon }} ;;
 {{ v() }} ;;
 {{ save(10,1,'rsqrt') }}
 {{ save(8,2) }}
 {# Initialize the low part of the seed, then refine twice. #}
 {{ v('ADD',true,scale='CR0') }} ; INC LR1 2 ; {{ aq() }} ;;
 {{ refine() }}
 {{ refine() }}

 SET LR3 LR2 ; SET LR4 LR2 ; SET LR5 CR0 ;;
 affine_loop:
 {# Gain = inverse standard deviation * channel weight. #}
 {{ load(10,[0,1]) }}
 SET LR6 LR5 ; LD.MULT R0 LR6 {{ cr.gamma }} ;;
 {{ product(0,first=true) }} ;;
 {{ product(1) }} ; ADD LR6 LR6 {{ cr.channels }} ; LD.MULT R0 LR6 {{ cr.gamma }} ;;
 {{ product(0) }} ;;
 {{ product(1) }} ; ADD LR6 LR6 {{ cr.channels }} ; LD.MULT R0 LR6 {{ cr.gamma }} ;;
 {{ product(0) }} ;;
 {{ save(12,2) }}
 {# Center the original input directly, then multiply both residual parts. #}
 {{ load(3,[0,1,2]) }}
 LD.MULT R0 LR3 {{ cr.in0 }} ;;
 {{ v(first=true,fmt=iq) }} ;;
 {% for k in range(3) %}
 {{ rc(k,'SUB') }} ;;
 {% endfor %}
 {{ save(14,2) }}
 {{ load(14,[0,1]) }}
 {{ load(12,['R0','R1']) }}
 {{ product(0,first=true) }} ;;
 {{ product(1) }} ;;
 {{ product(0,'R1') }} ;;
 {{ product(1,'R1') }} ; SET LR6 LR5 ; LD.MULT R0 LR6 {{ cr.beta }} ;;
 {% for k in range(3) %}
 {{ v() }}{% if not loop.last %} ; ADD LR6 LR6 {{ cr.channels }} ; LD.MULT R0 LR6 {{ cr.beta }}{% else %} ; INC LR5 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4{% endif %} ;;
 {% endfor %}
 ADD LR3 LR3 LR12 ; ADD LR4 LR4 LR12 ; BLT.S LR5 {{ cr.channels }} affine_loop ;;
 INC LR2 1 ;;
 BLT.S LR2 LR12 tile_loop ;;
 HALT ;;
