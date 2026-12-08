// A header comment: transition: var(--time-f13) must not rescue anything below.
const Bad = () => {
  const a = { transition: "opacity 200ms ease" };
  const b = { animationDuration: "1.5s" };
  const c = { style: "transition: transform 0.3s cubic-bezier(0.1, 0.2, 0.3, 0.4), opacity var(--time-f13)" };
  setTimeout(() => {
    go();
  }, 400);
  setInterval(tick, 1000);
  const d = { transitionTimingFunction: "cubic-bezier(0.2, 0, 0, 1)" };
  return <div />;
};
