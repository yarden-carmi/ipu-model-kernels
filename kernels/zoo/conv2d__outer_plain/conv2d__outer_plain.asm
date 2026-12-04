{% set chunks = (in0_d1 + 127) // 128 %}
{% set rowcount = ((3 * out0_d3 + 255) // 256) * 2 %}
{% macro step(reg, n) %}
{% for k in range(0, n|abs, 255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ reg }} {{ [255, n|abs-k]|min }} ;;
{% endfor %}
{% endmacro %}
{% macro fast_tap(y, x) %}
 SET LR8 LR5 ;;
 {{ step('LR8', ((y-padding)*in0_d3+x-padding)*chunks) }}
 {% for c in range(chunks) %}
 LD.MULT R0 LR8 {{cr.in0}} ;;
 LD.MULT.CYCLIC LR7 {{cr.weights}} LR11 ;;
 MULT.RC.VV LR11 R0 0 LR11 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR6 {{cr.full}}.L ; INC LR8 1 ; INC LR7 1 ;;
 {% endfor %}
{% endmacro %}
{% macro tap(y, x) %}
 SET LR13 LR3 ; SET LR14 LR4 ;;
 {{ step('LR13', y-padding) }}
 {{ step('LR14', x-padding) }}
 BLT.S LR13 CR0 skip_{{y}}_{{x}} ;;
 BGE.S LR13 {{cr.in0_d2}} skip_{{y}}_{{x}} ;;
 BLT.S LR14 CR0 skip_{{y}}_{{x}} ;;
 BGE.S LR14 {{cr.in0_d3}} skip_{{y}}_{{x}} ;;
 SET LR8 LR5 ;;
 {{ step('LR8', ((y-padding)*in0_d3+x-padding)*chunks) }}
 {% for c in range(chunks) %}
 LD.MULT R0 LR8 {{cr.in0}} ;;
 LD.MULT.CYCLIC LR7 {{cr.weights}} LR11 ;;
 MULT.RC.VV LR11 R0 0 LR11 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR6 {{cr.full}}.L ; INC LR8 1 ; INC LR7 1 ;;
 {% endfor %}
 B end_{{y}}_{{x}} ;;
skip_{{y}}_{{x}}:
 {{ step('LR7', chunks) }}
end_{{y}}_{{x}}:
{% endmacro %}

 SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
channel:
 SET LR2 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
group:
 SET LR12 LR2 ; SET LR15 LR1 ;;
 INC LR12 {{3*stride}} ; INC LR15 {{rowcount}} ;;
row_clear:
 SET LR6 CR0 ; LD.MULT.CYCLIC LR0 {{cr.weights}} LR11 ;;
 MULT.RC.VE LR11 CR0 0 LR11 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
row:
 BGE.S LR3 {{cr.yend}} group_finish ;;
 BGE.S LR3 LR12 group_finish ;;
 SET LR4 CR0 ;;
pixel:
 SET LR7 LR0 ; LD.MULT.CYCLIC LR0 {{cr.weights}} LR11 ;;
 MULT.RC.VE LR11 CR1 0 LR11 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR6 {{cr.one}}.L ; INC LR7 1 ;;
 {% if kh == 3 and kw == 3 and padding == 1 %}
 SET LR13 CR0 ; SET LR14 {{cr.in0_d2}} ;;
 INC LR13 1 ; DEC LR14 1 ;;
 BLT.S LR3 LR13 slow_taps ;;
 BGE.S LR3 LR14 slow_taps ;;
 SET LR14 {{cr.in0_d3}} ;;
 DEC LR14 1 ;;
 BLT.S LR4 LR13 slow_taps ;;
 BGE.S LR4 LR14 slow_taps ;;
 {% for y in range(kh) %}{% for x in range(kw) %}{{fast_tap(y,x)}}{% endfor %}{% endfor %}
 B taps_done ;;
slow_taps:
 {% endif %}
 {% for y in range(kh) %}{% for x in range(kw) %}{{tap(y,x)}}{% endfor %}{% endfor %}
 SET LR9 LR9 ;;
 {% if kh == 3 and kw == 3 and padding == 1 %}taps_done:{% endif %}
 INC LR6 1 ; INC LR4 {{stride}} ;;
 {{ step('LR5', stride*chunks) }}
 BLT.S LR6 {{cr.lanes}} no_store ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
 INC LR1 1 ;;
 SET LR6 CR0 ; LD.MULT.CYCLIC LR0 {{cr.weights}} LR11 ;;
 MULT.RC.VE LR11 CR0 0 LR11 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
no_store:
 BLT.S LR4 {{cr.xend}} pixel ;;
 {{step('LR5', stride*(in0_d3-out0_d3)*chunks)}}
 INC LR3 {{stride}} ;;
 B row ;;
group_finish:
 BEQ LR1 LR15 group_done ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
 INC LR1 1 ;;
 BEQ LR1 LR15 group_done ;;
 LD.MULT.CYCLIC LR0 {{cr.weights}} LR11 ;;
 MULT.RC.VE LR11 CR0 0 LR11 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
zero_rows:
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.one}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
 INC LR1 1 ;;
 BLT.S LR1 LR15 zero_rows ;;
 B group_done ;;
group_done:
 SET LR2 LR12 ;;
 BLT.S LR3 {{cr.yend}} group ;;
 ADD LR0 LR0 {{cr.channel_stride}} ;;
 BLT.S LR0 {{cr.weights_end}} channel ;;
 HALT ;;
