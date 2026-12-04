{% macro step(r,n) %}
{% for k in range(0,n|abs,255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-k]|min }} ;;
{% endfor %}
{% endmacro %}

{# LR15 selects cyclic slot 0. LR1 is the flat window origin. #}
 INC LR12 127 ;;
 {{ step('LR0', -padding) }}
 {{ step('LR1', -padding * (w + 1)) }}
oy:
 SET LR2 CR0 ;;
 {{ step('LR2', -padding) }}
ox:
{% if cin == 64 and kh == 3 and kw == 3 and padding == 1 and stride == 1 and cout <= 128 %}
 BLT.S LR0 CR0 slow ;;
 BLT.S LR2 CR0 slow ;;
 SET LR7 {{ cr.h }} ;;
 DEC LR7 2 ;;
 BGE.S LR0 LR7 slow ;;
 SET LR7 {{ cr.w }} ;;
 DEC LR7 2 ;;
 BGE.S LR2 LR7 slow ;;
 SET LR4 CR0 ;;
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 {{ 'CR1' if bias else 'CR0' }} 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ;;
 SET LR9 LR1 ; SET LR7 CR0 ;;
 LD.MULT R0 LR9 {{ cr.in0 }} ; INC LR7 61 ;;
 {% for y in range(3) %}
 {% for x in range(3) %}
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; SET LR11 CR0 ;;
 DEC LR11 1 ;;
fast_channel_{{y}}_{{x}}:
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; INC LR4 1 ; INC LR11 1 ; BLT.S LR11 LR7 fast_channel_{{y}}_{{x}} ;;
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ; INC LR4 1 {% if not (y == 2 and x == 2) %}; LD.MULT R0 LR9 {{ cr.in0 }} ; INC LR9 {{ 1 if x < 2 else w - 2 }}{% endif %} ;;
 {% endfor %}
 {% endfor %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; BEQ LR15 CR0 advance ;;
slow:
{% endif %}
 SET LR3 CR0 ; SET LR4 CR0 ;;
block:
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 {{ 'CR1' if bias else 'CR0' }} 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 CR0 ; SET LR14 LR1 ; INC LR4 1 ;;
ky:
{% if cin == 64 %}
 ADD LR7 LR0 LR5 ;;
 BLT.S LR7 CR0 skiprow ;;
 BGE.S LR7 {{ cr.h }} skiprow ;;
{% endif %}
 SET LR6 CR0 {% if cin == 64 %}; SET LR7 CR0{% endif %} ;;
{% if cin == 64 %}
 INC LR7 {{ kw }} ;;
{% endif %}
kx:
{% if cin == 64 %}
 ADD LR8 LR2 LR6 ;;
{% else %}
 ADD LR7 LR0 LR5 ; ADD LR8 LR2 LR6 ;;
 BLT.S LR7 CR0 skip ;;
 BGE.S LR7 {{ cr.h }} skip ;;
{% endif %}
 BLT.S LR8 CR0 skip ;;
 BGE.S LR8 {{ cr.w }} skip ;;
 ADD LR9 LR14 LR6 ; SET LR10 {{ cr.panel }} {% if cin == 64 %}; SET LR11 CR0{% endif %} ;;
{% if chunks > 1 %}
 SET LR7 LR9 ;;
{% for i in range(chunks - 1) %}
 ADD LR9 LR9 LR7 ;;
{% endfor %}
{% endif %}
chunk:
{% if cin == 64 %}
 LD.MULT R0 LR9 {{ cr.in0 }} ; DEC LR11 1 ;;
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
{% macro channel64(last) %}
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if not last %}; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15{% endif %} ; INC LR4 1 ; INC LR11 1 ;;
{% endmacro %}
{% for half in range(2) %}
{% for i in range(32) %}
 {{ channel64(half == 1 and i == 31) }}
{% endfor %}
{% endfor %}
{% else %}
 LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 CR0 ;;
 INC LR9 1 ; DEC LR11 1 ;;
channels:
 # Prime the cyclic register; each multiply then loads the next weight.
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; DEC LR10 16 ;;
{% macro channel(load_next) %}
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if load_next %}; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15{% endif %} ; INC LR4 1 ; INC LR11 1 {% if not load_next %}; BEQ LR10 CR0 next{% endif %} ;;
{% endmacro %}
{% for i in range(16) %}
 {{ channel(i < 15) }}
{% endfor %}
 BLT.S LR11 LR12 channels ;;
 BEQ LR15 CR0 chunk ;;
{% endif %}
{% if cin != 64 %}
skip:
 ADD LR4 LR4 {{ cr.panel }} ;;
{% endif %}
next:
{% if cin == 64 %}
 INC LR6 1 ;;
{% else %}
 INC LR6 1 ; SET LR7 CR0 ;;
 INC LR7 {{ kw }} ;;
{% endif %}
 BLT.S LR6 LR7 kx ;;
kyadvance:
 INC LR5 1 ; SET LR7 CR0 ;;
 {{ step('LR14', w) }}
 INC LR7 {{ kh }} ;;
 BLT.S LR5 LR7 ky ;;
 INC LR3 1 ;;
 BLT.S LR3 {{ cr.blocks }} fullstore ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; BEQ LR15 CR0 advance ;;
fullstore:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; BEQ LR15 CR0 block ;;
advance:
 INC LR1 {{ stride }} ; INC LR2 {{ stride }} ;;
 BLT.S LR2 {{ cr.xend }} ox ;;
 {{ step('LR1', stride * (w - wo)) }}
 INC LR0 {{ stride }} ;;
 BLT.S LR0 {{ cr.yend }} oy ;;
 HALT ;;
{% if cin == 64 %}
skip:
 ADD LR4 LR4 {{ cr.panel }} ; BEQ LR15 CR0 next ;;
skiprow:
 {{ step('LR4', kw * panel) }}
 BEQ LR15 CR0 kyadvance ;;
{% endif %}
