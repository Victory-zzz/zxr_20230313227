import ruleEngineTest from './RuleEngine.test';
import conditionEvaluatorTest from './ConditionEvaluator.test';
import conflictResolverTest from './ConflictResolver.test';
import persistenceTest from './Persistence.test';
import validationTest from './Validation.test';

export default function testsuite() {
  ruleEngineTest();
  conditionEvaluatorTest();
  conflictResolverTest();
  persistenceTest();
  validationTest();
}
