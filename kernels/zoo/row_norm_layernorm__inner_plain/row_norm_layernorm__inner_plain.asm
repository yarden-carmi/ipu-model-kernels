{% set q = cr.qf_affine ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set oq1 = cr.qf_out1 ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set xf = cr.pack ~ '.H' %}
{% macro number(r,n) %}
 SET {{r}} CR0 ;;
 {% if n <= 255 %}
 {% if n %}INC {{r}} {{n}} ;;{% endif %}
 {% else %}
 {% for bit in range(n.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
 {% if (n // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
 {% endfor %}
 {% endif %}
{% endmacro %}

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

{% macro encodex(reg, fmt, ds=full, pieces=3) %}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ fmt }} {{ cr.tmp }} {{ reg }} ;;
 {% for i in range(pieces - 1) %}
 LD.MULT R0 {{ reg }} {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ fmt }} ; ACC.SUB ; INC {{ reg }} 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ fmt }} {{ cr.tmp }} {{ reg }} ;;
 {% endfor %}
 INC {{ reg }} 1 ; INC LR2 1 ;;
{% endmacro %}

{% macro average(base, ncrow=3, nsum=3) %}
 SET LR10 CR0 ;;
 {% for cp in range(ncrow) %}
 SET LR9 CR0 ;; {% if base %}INC LR9 {{ base }} ;;{% endif %}
 {% for sp in range(nsum) %}
 LD.MULT.CYCLIC LR10 {{ cr.const }} LR0 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if cp == 0 and sp == 0 %}.FIRST{% endif %} ;;
 INC LR9 1 ;;
 {% endfor %}
 INC LR10 1 ;;
 {% endfor %}
{% endmacro %}

{% macro sum_chunk(ds, first) %}
 LD.MULT R0 LR2 {{ cr.in0 }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }} ; INC LR2 1 ;;
{% endmacro %}

{% macro center_chunk(ds) %}
 SET LR10 CR0 ;; INC LR10 10 ;;
 SET LR15 CR0 ;; INC LR15 4 ;;
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 LD.MULT R0 LR15 {{ cr.const }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
 LD.MULT.CYCLIC LR15 {{ cr.const }} LR0 ;;
 {% for p in range(3) %}
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR10 1 ;;
 {% endfor %}
 {{ encodex('LR3', xf, ds, 4) }}
{% endmacro %}

{% macro var_chunk(ds, first) %}
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }} ;;
 INC LR2 1 ;;
{% endmacro %}

{% macro vv2() %}
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ xf }} ; AGG.SUM LR0 {{ full }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ xf }} ; AGG.SUM LR0 {{ full }} ;;
{% endmacro %}

{% macro rsq(first=false) %}
 LD.MULT.CYCLIC LR3 {{ cr.tmp }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ xf }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ full }} ; INC LR3 1 ;;
{% endmacro %}

{% macro cvar_chunk(first) %}
 {{ rsq(first) }}
 LD.MULT R0 LR3 {{ cr.tmp }} ;; MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ xf }} ; AGG.SUM LR0 {{ full }} ;; MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ xf }} ; AGG.SUM LR0 {{ full }} ; INC LR3 1 ;;
 LD.MULT R0 LR3 {{ cr.tmp }} ;; MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ xf }} ; AGG.SUM LR0 {{ full }} ;; MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ xf }} ; AGG.SUM LR0 {{ full }} ; DEC LR3 1 ;;
 {{ rsq() }}
 LD.MULT R0 LR3 {{ cr.tmp }} ;; {{ vv2() }}
 {{ rsq() }}
 INC LR3 1 ;;
{% endmacro %}

{% macro affine_chunk(ds, tag) %}
 SET LR9 CR0 ;; INC LR9 40 ;;
 {% for p in range(3) %}
 LD.MULT R0 LR5 {{ cr.affine }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if p == 0 %}.FIRST{% endif %}{% if p < 2 %} ; ADD LR5 LR5 {{ cr.K }}{% endif %} ;;
 {% endfor %}
 SET LR10 CR0 ;; INC LR10 43 ;;
 {{ encodex('LR10', xf, full, 2) }}
 SUB LR5 LR5 {{ cr.K }} ;; SUB LR5 LR5 {{ cr.K }} ;; INC LR5 1 ;;
 SET LR10 CR0 ;; INC LR10 30 ;;
 {% for y in range(2) %}
 LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;; INC LR10 1 ;;
 SET LR15 CR0 ;; INC LR15 43 ;;
 {% for p in range(2) %}
 LD.MULT R0 LR15 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ xf }} ; ACC.ADD{% if y == 0 and p == 0 %}.FIRST{% endif %} ; INC LR15 1 ;;
 {% endfor %}
 {% endfor %}
 {{ encodex('LR9', xf, full, 2) }}
 {% for c in range(4) %}
 SET LR10 CR0 ;; INC LR10 40 ;;
 LD.MULT.CYCLIC LR3 {{ cr.tmp }} LR0 ;; INC LR3 1 ;;
 {% for p in range(2) %}
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ xf }} ; ACC.ADD{% if c == 0 and p == 0 %}.FIRST{% endif %} ; INC LR10 1 ;;
 {% endfor %}
 {% endfor %}
 {% for p in range(3) %}
 LD.MULT R0 LR6 {{ cr.affine }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if p < 2 %} ; ADD LR6 LR6 {{ cr.K }}{% endif %} ;;
 {% endfor %}
  SUB LR6 LR6 {{ cr.K }} ;; SUB LR6 LR6 {{ cr.K }} ;; INC LR6 1 ;;
 {% if out0_d2 <= 32 %}
 SET LR10 LR4 ;;
 {% for i in range(out0_d2) %}
 ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ ds }} {{ oq1 }} {{ cr.out1 }} LR4 ;;
 ADD LR4 LR4 {{ cr.K }} ;;
 {% endfor %}
 {% else %}
 SET LR9 CR0 ;; SET LR10 LR4 ;;
affine_dup_{{tag}}:
 ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ ds }} {{ oq1 }} {{ cr.out1 }} LR4 ;;
 ADD LR4 LR4 {{ cr.K }} ;; INC LR9 1 ;; {{ number('LR15', out0_d2) }} BLT.S LR9 LR15 affine_dup_{{tag}} ;;
 {% endif %}
 SET LR4 LR10 ;; INC LR4 1 ;;
{% endmacro %}

{% macro copy_chunk(ds) %}
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
 MULT.RC.VE LR0 {{ cr.copy_adjust }} 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ oq }} {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; INC LR2 1 ;;
{% endmacro %}

{% macro newton_rsqrt() %}
 SET LR9 CR0 ;; INC LR9 50 ;;
 {{ encodex('LR9', q, cr.pack ~ '.L', 3) }}
 SET LR2 CR0 ;; INC LR2 50 ;;
 SET LR15 CR0 ;; INC LR15 53 ;;
 SET LR9 CR0 ;; INC LR9 30 ;;
 LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR2 1 ;;
nwt_reloop:
 LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR2 1 ;;
 BLT.S LR2 LR15 nwt_reloop ;;
 SET LR9 CR0 ;; INC LR9 53 ;;
 {{ encodex('LR9', xf, full, 3) }}
 SET LR2 CR0 ;; INC LR2 30 ;;
 SET LR9 CR0 ;; INC LR9 56 ;;
 LD.MULT R0 LR2 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE identity {{ full }} {{ xf }} {{ cr.tmp }} LR9 ;;
 SET LR2 CR0 ;; INC LR2 53 ;;
 SET LR15 CR0 ;; INC LR15 56 ;;
 LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ xf }} ; ACC.ADD.FIRST ; INC LR2 1 ;;
nwt_tloop:
 LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ xf }} ; ACC.ADD ; INC LR2 1 ;;
 BLT.S LR2 LR15 nwt_tloop ;;
 SET LR9 CR0 ;; INC LR9 50 ;;
 {{ encodex('LR9', q, full, 3) }}
 SET LR15 CR0 ;; INC LR15 2 ;;
 LD.MULT R0 LR15 {{ cr.const }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 SET LR2 CR0 ;; INC LR2 50 ;;
 SET LR5 CR0 ;; INC LR5 53 ;;
 SET LR6 CR0 ;; INC LR6 60 ;;
 LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR15 {{ cr.const }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR2 1 ;;
nwt_cloop:
 LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR2 1 ;;
 BLT.S LR2 LR5 nwt_cloop ;;
 ACTIVATE.QUANTIZE identity {{ cr.pack }}.L {{ q }} {{ cr.tmp }} LR6 ;;
 SET LR2 CR0 ;; INC LR2 60 ;;
 LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR0 ;;
 SET LR2 CR0 ;; INC LR2 30 ;;
 LD.MULT R0 LR2 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
 SET LR9 CR0 ;; INC LR9 30 ;;
 {{ encodex('LR9', q, cr.pack ~ '.L', 3) }}
{% endmacro %}

 SET LR0 CR0 ;; SET LR11 CR0 ;; SET LR8 CR0 ;;
 SET LR12 CR0 ;; INC LR12 64 ;; SET LR14 {{ cr.K }} ;;
 DEC LR14 1 ;; LD.LUT 0 CR0 LR15 ;;
 INC LR15 1 ;; LD.LUT 1 CR0 LR15 ;;
 INC LR15 1 ;; LD.LUT 2 CR0 LR15 ;;
 INC LR15 1 ;; LD.LUT 3 CR0 LR15 ;;
 INC LR15 1 ;; LD.LUT 4 CR0 LR15 ;; SET LR4 CR0 ;; SET LR13 CR0 ;;
row_loop:
{# copy pass: out0 is the duplicated input #}
 SET LR9 CR0 ;;
copy_dup_outer:
 SET LR2 LR11 ;; SET LR7 CR0 ;;
 BEQ LR7 LR14 copy_tail ;;
copy_loop:
 {{ copy_chunk(full) }}
 INC LR7 1 ;; BLT.S LR7 LR14 copy_loop ;;
copy_tail:
 {{ copy_chunk(tail) }}
 INC LR9 1 ;; {{ number('LR15', out0_d2) }} BLT.S LR9 LR15 copy_dup_outer ;;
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
 {{ encodex('LR9', q, cr.pack ~ '.L', 3) }}
 {{ average(0, 2, 3) }}
 SET LR9 CR0 ;; INC LR9 10 ;;
 {{ encodex('LR9', q, full, 3) }}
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
 SET LR10 CR0 ;; INC LR10 3 ;; LD.MULT R0 LR10 {{ cr.const }} ;; MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR0 {{ full }} ;;
 BEQ LR7 LR14 cvar_tail ;;
cvar_loop:
 {{ cvar_chunk(false) }}
 INC LR7 1 ;; BLT.S LR7 LR14 cvar_loop ;;
cvar_tail:
 {{ cvar_chunk(false) }}
cvar_done:
 SET LR9 CR0 ;; INC LR9 20 ;;
 {{ encodex('LR9', q, cr.pack ~ '.L', 3) }}
 {{ average(20, 2, 3) }}
 SET LR10 CR0 ;; INC LR10 3 ;;
 LD.MULT R0 LR10 {{ cr.const }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 INC LR10 50 ;; ACTIVATE.QUANTIZE identity {{ full }} {{ xf }} {{ cr.tmp }} LR10 ;;
 SET LR9 CR0 ;; INC LR9 30 ;;
 ACTIVATE.QUANTIZE rsqrt {{ full }} {{ xf }} {{ cr.tmp }} LR9 ;;
 LD.MULT R0 LR10 {{ cr.tmp }} ;; MULT.VE LR0 CR1 0 LR0 {{ full }} {{ xf }} ; ACC.SUB ; INC LR10 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ xf }} {{ cr.tmp }} LR10 ;;
 LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;; LD.MULT R0 LR9 {{ cr.tmp }} ;; MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ xf }} ; ACC.ADD.FIRST ;;
 DEC LR10 1 ;; LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;; MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ xf }} ; ACC.ADD ;;
 INC LR9 1 ;; ACTIVATE.QUANTIZE identity {{ full }} {{ xf }} {{ cr.tmp }} LR9 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;; MULT.VE LR0 CR1 0 LR0 {{ full }} {{ xf }} ; ACC.SUB ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ xf }} {{ cr.tmp }} LR9 ;;
 SET LR10 CR0 ;; INC LR10 30 ;;
 LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;; LD.MULT R0 LR10 {{ cr.tmp }} ;; MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ xf }} ; ACC.ADD.FIRST ;;
 DEC LR9 1 ;; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;; MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ xf }} ; ACC.ADD ;;
 INC LR9 1 ;; ACTIVATE.QUANTIZE identity {{ full }} {{ xf }} {{ cr.tmp }} LR9 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;; MULT.VE LR0 CR1 0 LR0 {{ full }} {{ xf }} ; ACC.SUB ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ xf }} {{ cr.tmp }} LR9 ;;
 INC LR15 1 ;;
 LD.MULT R0 LR15 {{ cr.const }} ;; MULT.VE LR0 CR1 0 LR0 {{ full }} {{ xf }} ; ACC.ADD.FIRST ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ xf }} ; ACC.ADD ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ xf }} ; ACC.ADD ;;
 LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;; LD.MULT R0 LR15 {{ cr.const }} ;; MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ xf }} ; ACC.SUB ;;
 DEC LR9 1 ;; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;; MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ xf }} ; ACC.SUB ;;
 DEC LR9 1 ;; ACTIVATE.QUANTIZE identity {{ full }} {{ xf }} {{ cr.tmp }} LR9 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;; MULT.VE LR0 CR1 0 LR0 {{ full }} {{ xf }} ; ACC.SUB ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ xf }} {{ cr.tmp }} LR9 ;;
 LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;; LD.MULT R0 LR9 {{ cr.tmp }} ;; MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ xf }} ; ACC.ADD.FIRST ;;
 DEC LR9 1 ;; LD.MULT R0 LR9 {{ cr.tmp }} ;; MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ xf }} ; ACC.ADD ;;
 ACTIVATE.QUANTIZE identity {{ full }} {{ xf }} {{ cr.tmp }} LR10 ;;
 LD.MULT R0 LR10 {{ cr.tmp }} ;; MULT.VE LR0 CR1 0 LR0 {{ full }} {{ xf }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ xf }} {{ cr.tmp }} LR9 ;;
{# affine pass #}
 SET LR3 LR12 ;; SET LR5 CR0 ;; SET LR6 CR0 ;; SET LR7 CR0 ;;
 ADD LR6 LR6 {{ cr.K }} ;; ADD LR6 LR6 {{ cr.K }} ;; ADD LR6 LR6 {{ cr.K }} ;;
 {% if channels % 128 == 0 %}
 affine_loop:
 {{ affine_chunk(full, 'f') }}
 INC LR7 1 ;; BLT.S LR7 {{ cr.K }} affine_loop ;;
 {% else %}
 BEQ LR7 LR14 affine_tail ;;
affine_loop:
 {{ affine_chunk(full, 'f') }}
 INC LR7 1 ;; BLT.S LR7 LR14 affine_loop ;;
 affine_tail:
 {{ affine_chunk(tail, 't') }}
 {% endif %}
row_done:
 {{ number('LR15', (out0_d2 - 1) * ((channels + 127) // 128)) }}
 ADD LR4 LR4 LR15 ;;
 ADD LR11 LR11 {{ cr.K }} ;;
 ADD LR12 LR12 {{ cr.K }} ;; ADD LR12 LR12 {{ cr.K }} ;; ADD LR12 LR12 {{ cr.K }} ;; ADD LR12 LR12 {{ cr.K }} ;;
 INC LR8 1 ;;
 BLT.S LR8 LR1 row_loop ;;
 HALT ;;
