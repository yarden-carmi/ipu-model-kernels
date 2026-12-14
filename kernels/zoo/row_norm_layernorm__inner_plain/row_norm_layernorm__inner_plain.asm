{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set xf = cr.pack ~ '.H' %}

{% macro encode3(reg, ds=full) %}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ reg }} ;;
 LD.MULT R0 {{ reg }} {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC {{ reg }} 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ reg }} ;;
 LD.MULT R0 {{ reg }} {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC {{ reg }} 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ reg }} ;;
 INC {{ reg }} 1 ;;
{% endmacro %}

{% macro encode3s(reg) %}
 ACTIVATE.QUANTIZE identity {{ cr.pack }}.L {{ q }} {{ cr.tmp }} {{ reg }} ;;
 LD.MULT R0 {{ reg }} {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC {{ reg }} 1 ; ACTIVATE.QUANTIZE identity {{ cr.pack }}.L {{ q }} {{ cr.tmp }} {{ reg }} ;;
 LD.MULT R0 {{ reg }} {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC {{ reg }} 1 ; ACTIVATE.QUANTIZE identity {{ cr.pack }}.L {{ q }} {{ cr.tmp }} {{ reg }} ;;
 INC {{ reg }} 1 ;;
{% endmacro %}

{% macro encode2x(reg, ds=full) %}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ xf }} {{ cr.tmp }} {{ reg }} ;;
 LD.MULT R0 {{ reg }} {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ xf }} ; ACC.SUB ; INC {{ reg }} 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ xf }} {{ cr.tmp }} {{ reg }} ;;
 INC {{ reg }} 1 ;;
{% endmacro %}

{% macro average(base) %}
 SET LR10 CR0 ;;
 {% for cp in range(3) %}
 SET LR9 CR0 ;; {% if base %}INC LR9 {{ base }} ;;{% endif %}
 {% for sp in range(3) %}
 LD.MULT.CYCLIC LR10 {{ cr.crow }} LR0 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if cp == 0 and sp == 0 %}.FIRST{% endif %} ;;
 INC LR9 1 ;;
 {% endfor %}
 INC LR10 1 ;;
 {% endfor %}
{% endmacro %}

{% macro sum_chunk(ds, first) %}
 LD.MULT R0 LR2 {{ cr.in0 }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }} ;;
 INC LR2 1 ;;
{% endmacro %}

{% macro center_chunk(ds) %}
 SET LR10 CR0 ;; INC LR10 10 ;;
 SET LR15 CR0 ;; INC LR15 1 ;;
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 LD.MULT R0 LR15 {{ cr.epsilon }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
 LD.MULT.CYCLIC LR15 {{ cr.epsilon }} LR0 ;;
 {% for p in range(3) %}
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
 INC LR10 1 ;;
 {% endfor %}
 {{ encode2x('LR3', ds) }}
 INC LR2 1 ;;
{% endmacro %}

{% macro var_chunk(ds, first) %}
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }} ;;
 INC LR2 1 ;;
{% endmacro %}

{% macro cvar_chunk(first) %}
 LD.MULT.CYCLIC LR3 {{ cr.tmp }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ xf }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ full }} ;;
 INC LR3 1 ;;
 LD.MULT R0 LR3 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ xf }} ; AGG.SUM LR0 {{ full }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ xf }} ; AGG.SUM LR0 {{ full }} ;;
 LD.MULT.CYCLIC LR3 {{ cr.tmp }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ xf }} ; AGG.SUM LR0 {{ full }} ;;
 INC LR3 1 ;;
{% endmacro %}

{% macro affine_chunk(ds) %}
 SET LR9 CR0 ;; INC LR9 40 ;;
 SET LR10 CR0 ;; INC LR10 30 ;;
 LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
 {% for p in range(3) %}
 LD.MULT R0 LR5 {{ cr.gamma }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if p == 0 %}.FIRST{% endif %} ;;
 {% if p < 2 %}ADD LR5 LR5 {{ cr.K }} ;;{% endif %}
 {% endfor %}
 {{ encode2x('LR9') }}
 SUB LR5 LR5 LR13 ;; INC LR5 1 ;;
 {% for c in range(2) %}
 SET LR10 CR0 ;; INC LR10 40 ;;
 LD.MULT.CYCLIC LR3 {{ cr.tmp }} LR0 ;; INC LR3 1 ;;
 {% for p in range(2) %}
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ xf }} ; ACC.ADD{% if c == 0 and p == 0 %}.FIRST{% endif %} ;;
 INC LR10 1 ;;
 {% endfor %}
 {% endfor %}
 {% for p in range(3) %}
 LD.MULT R0 LR6 {{ cr.beta }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 {% if p < 2 %}ADD LR6 LR6 {{ cr.K }} ;;{% endif %}
 {% endfor %}
 SUB LR6 LR6 LR13 ;; INC LR6 1 ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ oq }} {{ cr.out0 }} LR4 ;;
 INC LR4 1 ;;
{% endmacro %}

 SET LR0 CR0 ;;
 SET LR11 CR0 ;;
 SET LR12 CR0 ;; INC LR12 64 ;;
 SET LR8 CR0 ;;
 SET LR14 {{ cr.K }} ;; DEC LR14 1 ;;
 LD.LUT 0 CR0 LR15 ;;
 INC LR15 1 ;; LD.LUT 1 CR0 LR15 ;;
 INC LR15 1 ;; LD.LUT 2 CR0 LR15 ;;
 INC LR15 1 ;; LD.LUT 3 CR0 LR15 ;;
 INC LR15 1 ;; LD.LUT 4 CR0 LR15 ;;
row_loop:
{# sum pass #}
 SET LR2 LR11 ;; SET LR7 CR0 ;;
 BEQ LR7 LR14 sum_tail ;;
 {{ sum_chunk(full, true) }}
 INC LR7 1 ;;
sum_loop:
 BEQ LR7 LR14 sum_tail ;;
 {{ sum_chunk(full, false) }}
 INC LR7 1 ;; B sum_loop ;;
sum_tail:
 BEQ LR7 LR0 sum_tail_first ;;
 {{ sum_chunk(tail, false) }}
 B sum_done ;;
sum_tail_first:
 {{ sum_chunk(tail, true) }}
sum_done:
 SET LR9 CR0 ;;
 {{ encode3s('LR9') }}
 {{ average(0) }}
 SET LR9 CR0 ;; INC LR9 10 ;;
 {{ encode3('LR9') }}
{# center pass #}
 SET LR2 LR11 ;; SET LR3 LR12 ;; SET LR7 CR0 ;;
 BEQ LR7 LR14 center_tail ;;
center_loop:
 {{ center_chunk(full) }}
 INC LR7 1 ;; BLT.S LR7 LR14 center_loop ;;
center_tail:
 {{ center_chunk(tail) }}
{# centred variance #}
 SET LR3 LR12 ;; SET LR7 CR0 ;;
 BEQ LR7 LR14 cvar_tail ;;
 {{ cvar_chunk(true) }}
 INC LR7 1 ;;
cvar_loop:
 BEQ LR7 LR14 cvar_tail ;;
 {{ cvar_chunk(false) }}
 INC LR7 1 ;; B cvar_loop ;;
cvar_tail:
 BEQ LR7 LR0 cvar_tail_first ;;
 {{ cvar_chunk(false) }}
 B cvar_done ;;
cvar_tail_first:
 {{ cvar_chunk(true) }}
cvar_done:
 SET LR9 CR0 ;; INC LR9 20 ;;
 {{ encode3s('LR9') }}
 {{ average(20) }}
 SET LR9 CR0 ;; INC LR9 50 ;;
 SET LR10 CR0 ;;
 LD.MULT R0 LR10 {{ cr.epsilon }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 SET LR9 CR0 ;; INC LR9 30 ;;
 ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR9 ;;
{# affine pass #}
 SET LR3 LR12 ;; SET LR4 LR11 ;; SET LR5 CR0 ;; SET LR6 CR0 ;; SET LR7 CR0 ;;
 BEQ LR7 LR14 affine_tail ;;
affine_loop:
 {{ affine_chunk(full) }}
 INC LR7 1 ;; BLT.S LR7 LR14 affine_loop ;;
affine_tail:
 {{ affine_chunk(tail) }}
 ADD LR11 LR11 {{ cr.K }} ;;
 ADD LR12 LR12 LR13 ;;
 INC LR8 1 ;;
 BLT.S LR8 {{ cr.rows }} row_loop ;;
 HALT ;;
