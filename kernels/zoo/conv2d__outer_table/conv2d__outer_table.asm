{% set ic = (cin+127)//128 %}
{% set oc = (cout+127)//128 %}
{% set ds = cr.ds128 ~ '.L' %}
{% set qw = cr.qf_weights ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro step(r,n) %}
{% for k in range(0,n,255) %} INC {{ r }} {{ [255,n-k]|min }} ;; {% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
 INC LR1 128 ; DEC LR13 1 ;;
{% for i in range(5) %}
 LD.LUT {{ i }} {{ cr.lut }} LR13 ; INC LR13 1 ;;
{% endfor %}
 SET LR2 CR0 ; SET LR3 CR0 ; SET LR15 CR0 ;;
 INC LR3 1 ; LD.MULT R1 LR15 {{ cr.weights }} ;;
chunk:
 SET LR5 CR0 ; SET LR6 CR0 ; SET LR8 LR2 ;;
 SET LR10 CR0 ; DEC LR8 {{ oc }} ; DEC LR5 1 ;;
{% for k in range(0,padding*ic,255) %} DEC LR5 {{ [255,padding*ic-k]|min }} ;; {% endfor %}
 {{ step('LR10',out0_d2-1) }}
pixel:
 SET LR4 LR5 ; SET LR13 LR3 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
 LD.MULT.CYCLIC LR13 {{ cr.weights }} LR1 ; INC LR13 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD.FIRST ; INC LR13 1 ;;
 MULT.RC.VE LR1 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ;;
{% for x in range(kw) %}
 {% if x < padding %}
 SET LR15 CR0 ;; {{ step('LR15',(padding-x+stride-1)//stride) }}
 BLT.S LR6 LR15 skip_{{x}} ;;
 {% endif %}
 {% if x > padding %}
 SET LR15 CR0 ;; {{ step('LR15',(in0_d2+padding-x+stride-1)//stride) }}
 BGE.S LR6 LR15 skip_{{x}} ;;
 {% endif %}
 {% for c in range(ic) %}
 {% set lanes = [128,cin-128*c]|min %}
 SET LR14 CR0 ; SET LR15 CR0 ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ;;
 DEC LR14 1 ; DEC LR13 1 ;;
 {% if lanes > 1 %}
 {% if lanes > 3 %} INC LR15 {{ lanes-3 }} ;; {% elif lanes == 2 %} DEC LR15 1 ;; {% endif %}
 LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;;
scalar_{{x}}_{{c}}:
 MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ; INC LR14 1 ; BLT.S LR14 LR15 scalar_{{x}}_{{c}} ;;
 {% else %} LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;; {% endif %}
 MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; INC LR13 1 ; INC LR14 1 ;;
 {% endfor %}
 {% if x != padding %}
 B end_{{x}} ;;
skip_{{x}}:
 INC LR4 {{ ic }} ;; {{ step('LR13',cin) }}
end_{{x}}:
 {% endif %}
{% endfor %}
 MULT.VE LR1 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.MAX ;;
 ACTIVATE.QUANTIZE generic {{ ds }} {{ qo }} {{ cr.out0 }} LR8 ; INC LR8 {{ oc }} ; INC LR5 {{ stride*ic }} ; INC LR6 1 ; BLT.S LR6 LR10 pixel ;;
 INC LR2 1 ; ADD LR3 LR3 {{ cr.weight_block }} ; SET LR15 CR0 ;;
 INC LR15 {{ oc }} ;;
 BLT.S LR2 LR15 chunk ;;
 HALT ;;
