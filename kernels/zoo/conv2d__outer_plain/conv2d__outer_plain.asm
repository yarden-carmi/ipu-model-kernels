{% macro step(r,n) %}
{% for k in range(0,n|abs,255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{r}} {{ [255,(n|abs)-k]|min }} ;;
{% endfor %}
{% endmacro %}
{% set chunks = (in0_d1 + 127) // 128 %}
{% set wp = 1 + kh * kw * chunks %}
{% macro tap(y,x) %}
 SET LR8 LR7 ; SET LR9 LR3 ;;
 {{ step('LR8',y) }}
 {{ step('LR9',x) }}
 BLT.S LR8 CR0 skip_{{y}}_{{x}} ;;
 BGE.S LR8 {{cr.hw}}.H skip_{{y}}_{{x}} ;;
 BLT.S LR9 CR0 skip_{{y}}_{{x}} ;;
 BGE.S LR9 {{cr.hw}}.L skip_{{y}}_{{x}} ;;
 ADD LR10 LR6 LR9 ;;
 {{ step('LR10',y * in0_d3) }}
 {% if chunks > 1 %}
 SET LR8 LR10 ;;
 {% for c in range(chunks - 1) %} ADD LR10 LR10 LR8 ;; {% endfor %}
 {% endif %}
 LD.MULT.CYCLIC LR10 {{cr.in0}} LR15 ;;
 {% for c in range(chunks) %}
 LD.MULT R0 LR11 {{cr.weights}} ;;
 MULT.RC.VV LR15 R0 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.full}}.L ; INC LR11 1 {% if c + 1 < chunks %}; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.in0}} LR15{% endif %} ;;
 {% endfor %}
 B end_{{y}}_{{x}} ;;
 skip_{{y}}_{{x}}:
 {{ step('LR11',chunks) }}
 end_{{y}}_{{x}}:
{% endmacro %}
 SET LR5 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
 SET LR15 CR0 ;;
channel:
 SET LR1 CR0 ;;
xpair:
 LD.MULT.CYCLIC LR5 {{cr.weights}} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
 SET LR2 CR0 ; SET LR4 CR0 ;;
xslot:
 SET LR3 LR1 ;;
 {{ step('LR3',-padding) }}
 SET LR6 CR0 ; SET LR7 CR0 ;;
 {{ step('LR6',-padding * in0_d3) }}
 {{ step('LR7',-padding) }}
yloop:
 SET LR11 LR5 ;;
 INC LR11 1 ;;
 {% for y in range(kh) %}{% for x in range(kw) %}{{tap(y,x)}}{% endfor %}{% endfor %}
 INC LR4 1 ; INC LR7 {{stride}} ;;
 {{ step('LR6',stride * in0_d3) }}
 BLT.S LR7 {{cr.yend}} yloop ;;
 INC LR2 1 ; INC LR1 {{stride}} ;;
 BGE.S LR1 {{cr.xend}} store ;;
 BEQ LR2 CR1 xslot ;;
store:
 {% if out0_d3 % 2 %}
 BEQ LR2 CR1 last_store ;;
 {% endif %}
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.outmask}}.L {{cr.qf_out0}}.L {{cr.out0}} LR13 ;;
 INC LR13 1 ;;
 {% if out0_d3 % 2 %} B stored ;;
last_store:
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.outmask}}.H {{cr.qf_out0}}.L {{cr.out0}} LR13 ;;
 INC LR13 1 ;;
stored:
 {% endif %}
 BLT.S LR1 {{cr.xend}} xpair ;;
 INC LR12 1 ;;
 {{ step('LR5',wp) }}
 BLT.S LR12 {{cr.outchannels}} channel ;;
 HALT ;;
