{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro offset(r, n) %}
{% for i in range(0, n|abs, 255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255, (n|abs)-i]|min }} ;;
{% endfor %}
{% endmacro %}
{% macro tap(ky, kx) %}
{% set tag = ky ~ '_' ~ kx %}
 SET LR6 LR2 ; SET LR7 LR3 ; SET LR9 LR12 ;;
 {{ offset('LR6', ky) }}{{ offset('LR7', kx) }}
 BLT.S LR6 CR0 skip_{{tag}} ;;
 BGE.S LR6 {{ cr.height }} skip_{{tag}} ;;
 BLT.S LR7 CR0 skip_{{tag}} ;;
 BGE.S LR7 {{ cr.width }} skip_{{tag}} ;;
 {{ offset('LR9', (ky * in0_d3 + kx) * ib) }}
{% for c in range(ib) %}
 LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR8 CR0 ; SET LR11 CR0 ;;
 {{ offset('LR11', [128, in0_d1 - 128*c]|min - 1) }}
 LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
mac_{{tag}}_{{c}}:
 MULT.RC.VE LR14 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ;;
 SET LR15 LR8 ; INC LR8 1 ; INC LR5 1 ; MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; BLT.S LR8 LR11 mac_{{tag}}_{{c}} ;;
 INC LR9 1 ;;
{% endfor %}
 B end_{{tag}} ;;
skip_{{tag}}:
 ADD LR5 LR5 {{ cr.tap_rows }} ;;
end_{{tag}}:
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR12 CR0 ;;
 {{ offset('LR2', -padding) }}{{ offset('LR12', -padding * (in0_d3+1)*ib) }}
out_y:
 SET LR3 CR0 ;;
 {{ offset('LR3', -padding) }}
out_x:
 SET LR5 CR0 ; SET LR14 CR0 ;;
block:
 LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
 INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
 LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
 INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
{% for ky in range(kh) %}{% for kx in range(kw) %}{{ tap(ky,kx) }}{% endfor %}{% endfor %}
{% if out0_d1 % 128 %}
 BEQ LR5 {{ cr.weight_end }} tail ;;
{% endif %}
 ACTIVATE.QUANTIZE identity {{ full }} {{ qo }} {{ cr.out0 }} LR1 ;;
 INC LR1 1 ; BLT.S LR5 {{ cr.weight_end }} block ;;
{% if out0_d1 % 128 %}
 B next_pixel ;;
tail:
 ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR1 ;;
 INC LR1 1 ;;
next_pixel:
{% endif %}
 INC LR3 {{ stride }} ; INC LR12 {{ stride * ib }} ;;
 BLT.S LR3 {{ cr.x_end }} out_x ;;
 {{ offset('LR12', stride * ib * (in0_d3-out0_d3)) }}
 INC LR2 {{ stride }} ;;
 BLT.S LR2 {{ cr.y_end }} out_y ;;
 HALT ;;
