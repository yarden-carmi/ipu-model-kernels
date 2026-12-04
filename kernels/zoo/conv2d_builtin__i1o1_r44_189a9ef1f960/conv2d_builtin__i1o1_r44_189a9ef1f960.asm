{% if cin == 64 and cout == 64 and groups == 1 and kh == 3 and kw == 3 and stride == 1 %}
{% macro sample(dy, dx, half, tag) %}
 LD.MULT R0 LR6 {{ cr.weights }} ; SET LR9 LR1 ; {% if half %}ADD LR11 LR6 LR6{% else %}SET LR11 CR0{% endif %} ;;
 {% if dy < 0 %}BEQ LR0 CR0 missing_{{tag}} ;; SUB LR9 LR9 {{cr.w}} ;;
 {% elif dy > 0 %}BEQ LR0 LR7 missing_{{tag}} ;; ADD LR9 LR9 {{cr.w}} ;;{% endif %}
 {% if dx < 0 %}BEQ LR2 CR0 missing_{{tag}} ;; DEC LR9 1 ;;
 {% elif dx > 0 %}BEQ LR2 LR8 missing_{{tag}} ;; INC LR9 1 ;;{% endif %}
 LD.MULT R0 LR9 {{cr.in0}} ;;
 missing_{{tag}}:
 MULT.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.STRIDE 64 off on LR11 ;;
{% endmacro %}
 SET LR15 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
 SET LR2 CR0 ; SET LR13 CR0 ; SET LR6 CR0 ;;
 SET LR7 CR0 ; SET LR8 CR0 ;;
 INC LR6 1 ; INC LR7 {{h - 1}} ; INC LR8 {{w - 1}} ;;
 DEC LR13 1 ;;
batch_fast:
 SET LR0 CR0 ;;
row_fast:
 SET LR2 CR0 ;;
pixel_fast:
 SET LR5 CR0 ;;
 DEC LR5 1 ;;
 {% for p in range(5) %}
 {% set t = 2*p %}
 {{ sample(t//3-1,t%3-1,0,'a' ~ p) }}
 {% if t+1 < 9 %}
 {{ sample((t+1)//3-1,(t+1)%3-1,1,'b' ~ p) }}
 {% else %}
 LD.MULT R0 LR6 {{cr.weights}} ; ADD LR11 LR6 LR6 ;;
 MULT.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.STRIDE 64 off on LR11 ;;
 {% endif %}
 ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_in0}}.L {{cr.patches}} LR5 ; INC LR5 1 {% if p == 4 %}; SET LR11 CR0{% endif %} ;;
 {% endfor %}
 SET LR4 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
 LD.MULT.CYCLIC LR4 {{cr.weights}} LR15 ; INC LR11 128 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
 DEC LR5 1 ; INC LR4 1 ;;
 LD.MULT.CYCLIC LR5 {{cr.patches}} LR15 ; INC LR5 1 ; SET LR12 LR11 ;;
 LD.MULT.CYCLIC LR5 {{cr.patches}} LR11 ; INC LR5 1 ; INC LR12 128 ;;
 LD.MULT.CYCLIC LR5 {{cr.patches}} LR12 ; INC LR5 1 ; SET LR14 LR12 ;;
 INC LR14 128 ;;
 LD.MULT.CYCLIC LR5 {{cr.patches}} LR14 ; INC LR5 1 ;;
 LD.MULT R0 LR4 {{cr.weights}} ; INC LR4 1 ; INC LR5 1 ;;
 SET LR9 CR0 ;;
 INC LR9 63 ;;
channel_fast:
 MULT.RC.VV LR15 R0 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR3 {{cr.full}}.L ; LD.MULT R0 LR4 {{cr.weights}} ; INC LR4 1 ;;
 MULT.RC.VV LR11 R0 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR3 {{cr.full}}.L ; LD.MULT R0 LR4 {{cr.weights}} ; INC LR4 1 ;;
 MULT.RC.VV LR12 R0 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR3 {{cr.full}}.L ; LD.MULT R0 LR4 {{cr.weights}} ; INC LR4 1 ;;
 MULT.RC.VV LR14 R0 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR3 {{cr.full}}.L ; LD.MULT R0 LR4 {{cr.weights}} ; INC LR4 1 ;;
 LD.MULT.CYCLIC LR5 {{cr.patches}} LR15 ;;
 MULT.RC.VV LR15 R0 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR3 {{cr.full}}.L ; LD.MULT R0 LR4 {{cr.weights}} ; INC LR4 1 ;;
 LD.MULT.CYCLIC LR15 {{cr.patches}} LR15 ; INC LR3 1 ; BLT.S LR3 LR9 channel_fast ;;
 ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR13 ; INC LR13 1 ; INC LR1 1 ; INC LR2 1 ;;
 BLT.S LR2 {{cr.w}} pixel_fast ;;
 INC LR0 1 ; BLT.S LR0 LR7 row_fast ;;
 BEQ LR0 LR7 row_fast ;;
 DEC LR10 1 ;;
 BLT.S CR0 LR10 batch_fast ;;
 HALT ;;
{% else %}
{% macro step(r,n) %}
{% for k in range(0,n|abs,255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-k]|min }} ;;
{% endfor %}
{% endmacro %}
 {# Folded rows are bias, then (ky, kx, input channel). #}
{# The multiplier reads slot zero before the load replaces it. #}
{% macro prime() %}
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
{% endmacro %}
{% macro accumulate(src, first='ACC.ADD', more=false, advance='', branch='', updates='') %}
 MULT.RC.VE LR15 {{ src }} 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; {{ first }} ; INC LR4 1 {% if more %}; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15{% endif %}{% if advance %} ; INC {{ advance }} 2{% endif %} {{ updates }}{% if branch %} ; {{ branch }}{% endif %} ;;
{% endmacro %}
{% macro channel_pair(i, more=true, branch='', updates='') %}
 {{ accumulate('LR11' if i % 2 == 0 else 'LR12', more=more, advance=('LR12' if i % 2 == 0 else 'LR11') if more else '', branch=branch, updates=updates) }}
{% endmacro %}
{% macro tap(k, branch='', updates='') %}
 LD.MULT R0 LR9 {{ cr.in0 }} ; INC LR9 1 ; SET LR11 CR0 ; SET LR12 CR0 ;;
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; DEC LR12 1 ;;
{% if cin == 64 %}
{% for i in range(32) %}
 {{ channel_pair(i) }}
{% endfor %}
{% for i in range(31) %}
 {{ channel_pair(i) }}
{% endfor %}
 {{ channel_pair(63, false, branch, updates) }}
{% else %}
{% if cin > 16 %}
channel{{ k }}:
{% for i in range(16) %}
 {{ channel_pair(i, branch=('BLT.S LR11 ' ~ cr.panel_end ~ ' channel' ~ k) if i == 15 else '') }}
{% endfor %}
{% endif %}
{% for i in range((cin - 1) % 16) %}
 {{ channel_pair(i) }}
{% endfor %}
 {{ channel_pair(cin - 1, false, branch, updates) }}
{% endif %}
{% endmacro %}
{% macro store(ds) %}
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ;;
{% endmacro %}
 SET LR15 CR0 ; SET LR13 CR0 ; SET LR1 CR0 ;;
 SET LR5 CR0 ;;
 INC LR5 {{h}} ;;
 DEC LR13 1 ;;
batch:
 SET LR0 CR0 ;;
oy:
 SET LR2 CR0 ; SET LR6 LR0 ;;
 INC LR6 1 ;;
 BLT.S LR6 LR5 ox ;;
 DEC LR6 1 ;;
ox:
 SET LR3 CR0 ; SET LR4 CR0 ;;
block:
 {{ prime() }}
 {{ accumulate('CR1', 'ACC.ADD.FIRST') }}
 SUB LR14 LR1 {{ cr.w }} ; SET LR8 LR2 ; SET LR7 LR0 ;;
 INC LR8 1 ; DEC LR7 1 ; DEC LR14 2 ; BEQ LR0 CR0 skip_top ;;
ky:
 SET LR9 LR14 ; BEQ LR2 CR0 skip_left ;;
 {{ tap(0) }}
 center:
 {{ tap(1, 'BGE.S LR8 ' ~ cr.w ~ ' skip_right') }}
 {{ tap(2, 'BLT.S LR7 LR6 ky', '; INC LR7 1 ; ADD LR14 LR14 ' ~ cr.w) }}
 finish:
{% if cout > 128 %}
 INC LR3 1 ;;
 BGE.S LR3 {{ cr.blocks }} last_block ;;
 {{ store(cr.full) }}
 BEQ LR15 CR0 block ;;
 last_block:
{% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; INC LR1 {{ stride }} ; INC LR2 {{ stride }} ;;
 BLT.S LR2 {{ cr.x_end }} ox ;;
 {{ step('LR1', stride*w-((w+2*padding-kw)//stride+1)*stride) }}
 INC LR0 {{ stride }} ;;
 BLT.S LR0 {{ cr.y_end }} oy ;;
 {{ step('LR1', (h-((h+2*padding-kh)//stride+1)*stride)*w) }}
 DEC LR10 1 ;;
 BLT.S CR0 LR10 batch ;;
 HALT ;;
 skip_top:
 ADD LR4 LR4 {{ cr.tap_rows }} ;;
 ADD LR4 LR4 {{ cr.tap_rows }} ;;
 ADD LR4 LR4 {{ cr.tap_rows }} ; INC LR7 1 ; ADD LR14 LR14 {{ cr.w }} ; BEQ LR15 CR0 ky ;;
 skip_right:
 ADD LR4 LR4 {{ cr.tap_rows }} ; INC LR7 1 ; ADD LR14 LR14 {{ cr.w }} ; BLT.S LR7 LR6 ky ;;
 BEQ LR15 CR0 finish ;;
 skip_left:
 ADD LR4 LR4 {{ cr.tap_rows }} ; INC LR9 1 ; BEQ LR15 CR0 center ;;
{% endif %}
