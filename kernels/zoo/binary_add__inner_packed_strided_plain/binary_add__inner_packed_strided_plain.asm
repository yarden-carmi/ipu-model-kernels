{#
  Output row k = 3*d1 + c (d1 in 0..1499, c in 0..2): lane j = d2 - 128c, d2 = 128c + 32a + b (a 0..3, b 0..31).
  Raw element q = d1 + 1500*d2 sits at row q // 128, lane q % 128 of in0. Within group b (a = 0..3) the lane is
  fixed (L_b) and the row steps by 375. Group b+1 has lane L_b + 92 (mod 128) and row + 11 (+1 if L_b >= 36).
  Timing: LD and MULT read LRs after the word's LR writes; branches read cycle-start values.
  LR map: LR0 0, LR1 row pointer, LR2 lane, LR3 dest lane (mod 128), LR4 out row, LR5 floor(d1/128),
  LR6 row base W0 of the row, LR7 36, LR8 c countdown, LR9 lane0+1, LR12 375, LR13 1113, LR14 1114, LR15 4499.
#}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR9 CR1 ; SET LR3 CR11 ; SET LR7 CR11 ;;
    DEC LR3 33 ; SUB LR7 LR7 CR9 ; INC LR8 2 ;;
    SET LR12 CR11 ; SET LR15 CR10 ;;
    ADD LR12 LR12 CR11 ; ADD LR15 LR15 CR10 ;;
    ADD LR12 LR12 CR11 ; ADD LR15 LR15 CR10 ;;
    DEC LR12 9 ; DEC LR15 1 ;;
    ADD LR13 LR12 LR12 ;;
    ADD LR13 LR13 LR12 ;;
    DEC LR13 12 ;;
    ADD LR14 LR13 CR1 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% macro mul(extra, ld) %}
    MULT.EE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; {{ ld }} ; {{ extra }} ;;
{% endmacro %}
{% for b in range(32) %}
{% if b == 0 %}
g0_e0:
    {{ mul("ADD LR1 LR1 LR12 ; INC LR3 33", "LD.MULT R0 LR1 " ~ cr.in0) }}
{% else %}
g{{ b }}_e0b:
    {{ mul("ADD LR1 LR1 LR12 ; INC LR3 33 ; DEC LR2 36", "LD.MULT R0 LR1 " ~ cr.in0) }}
{% endif %}
g{{ b }}_e1:
    {{ mul("ADD LR1 LR1 LR12 ; INC LR3 32", "LD.MULT R0 LR1 " ~ cr.in0) }}
g{{ b }}_e2:
    {{ mul("ADD LR1 LR1 LR12 ; INC LR3 32 ; BLT.S LR2 LR7 g" ~ b ~ "_e3a", "LD.MULT R0 LR1 " ~ cr.in0) }}
{% if b == 31 %}
    {{ mul("INC LR3 32 ; B y0", "LD.MULT R0 LR4 " ~ cr.in1) }}
g{{ b }}_e3a:
    {{ mul("INC LR3 32 ; B y0", "LD.MULT R0 LR4 " ~ cr.in1) }}
{% else %}
    {{ mul("SUB LR1 LR1 LR13 ; INC LR3 32 ; B g" ~ (b + 1) ~ "_e0b", "LD.MULT R0 LR1 " ~ cr.in0) }}
g{{ b }}_e3a:
    {{ mul("SUB LR1 LR1 LR14 ; INC LR3 32 ; B g" ~ (b + 1) ~ "_e0a", "LD.MULT R0 LR1 " ~ cr.in0) }}
g{{ b + 1 }}_e0a:
    {{ mul("ADD LR1 LR1 LR12 ; INC LR3 33 ; INC LR2 92 ; B g" ~ (b + 1) ~ "_e1", "LD.MULT R0 LR1 " ~ cr.in0) }}
{% endif %}
{% endfor %}
y0:
    DEC LR8 1 ; BEQ LR8 CR0 yc2 ;;
ync:
    ADD LR6 LR6 CR10 ; SET LR2 LR9 ;;
    DEC LR2 1 ; SET LR1 LR6 ; B x1 ;;
yc2:
    INC LR8 3 ; BGE.S LR9 CR11 ywrap ;;
    INC LR9 1 ; SET LR1 LR5 ;;
    SET LR2 LR9 ; SET LR6 LR5 ;;
    DEC LR2 1 ; B x1 ;;
ywrap:
    INC LR5 1 ; SET LR9 CR1 ;;
    SET LR1 LR5 ; SET LR6 LR5 ;;
    SET LR2 CR0 ; B x1 ;;
x1:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.in0 }} ; DEC LR3 32 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; BLT.S LR4 LR15 g0_e0 ;;
    HALT ;;
